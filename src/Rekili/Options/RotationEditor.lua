local addon, ns = ...
local Rekili = _G[addon]
local L = ns.L
local E = {}
ns.RotationEditor = E

local selection = setmetatable({}, { __mode = "k" })
local originals = setmetatable({}, { __mode = "k" })
local bound = setmetatable({}, { __mode = "k" })
local empty = {}

local function getPack(name)
    return name and rawget(Rekili.DB.profile.packs, name)
end

local function writable(name, list)
    local pack = getPack(name)
    if pack and not pack.builtIn and pack.lists then
        return pack, rawget(pack.lists, list)
    end
end

-- AceDB supplies a disabled Wait in new lists. Only our own empty slots stand for an empty editor.
local function isPlaceholder(pack, list, rows)
    local first = rows[1]
    return pack.rotationEmpty and pack.rotationEmpty[list] and #rows == 1 and first.action == "wait"
        and first.enabled == false and not first.criteria and not first.description
end

function E.Rows(name, list)
    local pack = getPack(name)
    local rows = pack and pack.lists and rawget(pack.lists, list)
    if not rows or isPlaceholder(pack, list, rows) then
        return empty
    end
    if not bound[rows] then
        -- Restore only an edit that still belongs to this action and expression. A source import can replace both.
        local changes = pack.rotationChanges and pack.rotationChanges[list]
        for i, change in pairs(changes or empty) do
            local row = rows[i]
            if row and row.action == change.action and (row.criteria or "") == change.value then
                originals[row] = change.original
            end
        end
        bound[rows] = true
    end
    return rows
end

function E.Original(entry)
    return originals[entry]
end

-- A moved row keeps its undo value by identity in memory. Persist only edited conditions, outside the APL.
function E.SaveOriginals(pack, list)
    local changes
    for i, row in ipairs(pack.lists[list]) do
        local original = originals[row]
        if original ~= nil then
            changes = changes or {}
            changes[i] = { original = original, value = row.criteria or "", action = row.action }
        end
    end
    if changes or pack.rotationChanges then
        pack.rotationChanges = pack.rotationChanges or {}
        pack.rotationChanges[list] = changes
        if not next(pack.rotationChanges) then
            pack.rotationChanges = nil
        end
    end
end

-- Compare the actual row, including nested sequence steps. Whitespace in a
-- caption or a quoted setting is data, unlike spacing between APL operators.
local function sameValue(old, new, key)
    if old == new then
        return true
    end
    if (key == "criteria" or key == "target_if") and type(old) == "string" and type(new) == "string" then
        return not old:find("[\"']") and not new:find("[\"']") and ns.SpaceOut(old) == ns.SpaceOut(new)
    end
    if type(old) ~= "table" or type(new) ~= "table" then
        return false
    end
    for k, v in pairs(old) do
        if not sameValue(v, rawget(new, k), k) then
            return false
        end
    end
    for k in pairs(new) do
        if rawget(old, k) == nil then
            return false
        end
    end
    return true
end

-- Undo records and selection belong to a row, not its position. Match duplicates
-- once each in source order and never move edit history between unrelated lists.
function E.Reimport(name, lists)
    local pack = getPack(name)
    local changed = false
    for list, incoming in pairs(lists) do
        local old = rawget(pack.lists, list)
        if old and not isPlaceholder(pack, list, old) and sameValue(old, incoming) then
            E.Rows(name, list) -- bind saved originals before rebuilding the change index
            lists[list] = old
        else
            changed = true
            if old then
                local candidates = {}
                for _, row in ipairs(E.Rows(name, list)) do
                    local action = row.action or false
                    local group = candidates[action] or {}
                    candidates[action], group[#group + 1] = group, row
                end
                for i, row in ipairs(incoming) do
                    local group = candidates[row.action or false] or empty
                    for j, candidate in ipairs(group) do
                        if candidate and sameValue(candidate, row) then
                            incoming[i], group[j] = candidate, false
                            break
                        end
                    end
                end
            end
        end
    end
    for list in pairs(pack.lists) do
        if not lists[list] then
            changed = true
        end
    end
    if not changed then
        return false
    end
    table.wipe(pack.lists)
    pack.rotationChanges, pack.rotationEmpty = nil, nil
    for list, rows in pairs(lists) do
        pack.lists[list] = rows
        E.SaveOriginals(pack, list)
    end
    return true
end

function E.Select(name, list, index)
    local pack = getPack(name)
    if not pack or not pack.lists or not pack.lists[list] then
        return
    end
    local rows = E.Rows(name, list)
    selection[pack] = { list = list, row = index and rows[index] }
end

function E.Context(name)
    local pack = getPack(name)
    if not pack then
        return
    end
    local picked = selection[pack]
    local list = picked and pack.lists[picked.list] and picked.list or "default"
    if not pack.lists[list] then
        list = next(pack.lists) or "default"
    end
    if picked and picked.row then
        for index, row in ipairs(E.Rows(name, list)) do
            if row == picked.row then
                return pack, list, index
            end
        end
    end
    return pack, list, nil
end

local function availableName(base, copy)
    local name, number = base, 1
    if copy then
        local root, suffix = base:match("^(.+) %((%d+)%)$")
        base, number = root or base, tonumber(suffix) or 1
    end
    while getPack(name) do
        number = number + 1
        name = base .. " (" .. number .. ")"
    end
    return name
end

function E.Create(spec, name)
    if not spec or not Rekili.Engine.Registry.Specs()[spec] then
        return
    end
    name = name or availableName(L["My rotation"])
    if name == "" or getPack(name) then
        return
    end
    local pack = Rekili.DB.profile.packs[name]
    pack.spec = spec
    pack.rotationEmpty = { default = true, precombat = true }
    ns.PackID(name)
    Rekili:EmbedPackOptions()
    Rekili:LoadScripts()
    Rekili:OpenRotationEditor(name, "default")
    return name
end

function E.New(name)
    local pack = getPack(name)
    return E.Create(pack and pack.spec or Rekili.Engine.Output.status.specID)
end

function E.Copy(name)
    local pack, list, index = E.Context(name)
    if not pack then
        return
    end
    local newName = availableName(name, true)
    local copy = ns.tableCopy(pack)
    copy.basedOn, copy.rotationChanges = name, nil
    ns.CopyPack(name, newName, copy)
    Rekili:EmbedPackOptions()
    Rekili:LoadScripts()
    Rekili:ReviewPacks()
    Rekili:OpenRotationEditor(newName, list, index)
    return newName
end

function E.Activate(name)
    local pack = getPack(name)
    if pack then
        return Rekili:ActivatePack(pack.spec, name)
    end
end

local function changed(name, list, index)
    if index then
        E.ReloadRow(name, list, index)
    else
        -- Moving, enabling or deleting a row changes which script IDs the recommendation walk can visit.
        Rekili:LoadScripts()
        Rekili:ReviewPacks()
    end
    if Rekili:GetActivePack() == name then
        Rekili:ForceUpdate("ROTATION_EDITOR")
    end
end

function E.Insert(name, list, index, action)
    local pack, rows = writable(name, list)
    if not rows or not Rekili.Engine.Registry.Abilities()[action] then
        return
    end
    local visible = E.Rows(name, list)
    index = index or #visible + 1
    if index < 1 or index > #visible + 1 then
        return
    end
    local row = { enabled = true, action = action }
    if visible == empty and #rows > 0 then
        rows[1] = row
    else
        table.insert(rows, index, row)
    end
    if pack.rotationEmpty then
        pack.rotationEmpty[list] = nil
    end
    E.SaveOriginals(pack, list)
    E.Select(name, list, index)
    changed(name)
    return index
end

function E.Move(name, list, index, delta)
    local pack, rows = writable(name, list)
    if not rows or not index or (delta ~= 1 and delta ~= -1) then
        return
    end
    local visible = E.Rows(name, list)
    local target = index + delta
    if not visible[index] or not visible[target] then
        return
    end
    rows[index], rows[target] = rows[target], rows[index]
    E.SaveOriginals(pack, list)
    E.Select(name, list, target)
    changed(name)
    return target
end

function E.Remove(name, list, index)
    local pack, rows = writable(name, list)
    if not rows or not E.Rows(name, list)[index] then
        return
    end
    table.remove(rows, index)
    local selected = math.min(index, #rows)
    if selected == 0 then
        -- The legacy entry form requires one backing slot, including after an AceDB reload.
        rows[1] = { action = "wait", enabled = false }
        pack.rotationEmpty = pack.rotationEmpty or {}
        pack.rotationEmpty[list] = true
        selected = nil
    end
    E.SaveOriginals(pack, list)
    E.Select(name, list, selected)
    changed(name)
    return true
end

local function editableRow(name, list, index)
    local pack = writable(name, list)
    if pack then
        return E.Rows(name, list)[index], pack
    end
end

function E.SetAction(name, list, index, action)
    local row, pack = editableRow(name, list, index)
    if not row or not Rekili.Engine.Registry.Abilities()[action] then
        return
    end
    row.action = action
    E.SaveOriginals(pack, list)
    changed(name)
    return true
end

function E.SetEnabled(name, list, index, enabled)
    local row = editableRow(name, list, index)
    if not row then
        return
    end
    row.enabled = enabled == true
    changed(name)
    return true
end

function E.SetCriteria(name, list, index, value)
    local row, pack = editableRow(name, list, index)
    if not row or type(value) ~= "string" then
        return
    end
    local previous = row.criteria or ""
    if value == previous then
        return true
    end
    if originals[row] == nil then
        originals[row] = previous
    end
    row.criteria = value ~= "" and value or nil
    if value == originals[row] then
        originals[row] = nil
    end
    E.SaveOriginals(pack, list)
    changed(name, list, index)
    return true
end

function E.ResetCriteria(name, list, index)
    local row = editableRow(name, list, index)
    if row and originals[row] ~= nil then
        return E.SetCriteria(name, list, index, originals[row])
    end
end
