-- The list selector and entry toolbar. Each selected entry delegates its own fields to PackActions.
local addon, ns = ...
local Rekili = _G[ addon ]
local L = ns.L
local Registry = Rekili.Engine.Registry
local Packs = ns.PackOptions
local packControl = Packs.control
local AbilityLabel = ns.RotationEditor.ActionLabel
local RedX = ns.MenuIcon( "RedX" )
local scripts = Rekili.Scripts
local insert, remove, format = table.insert, table.remove, string.format

local function addListSelector( args, pack )
    args.listName = {
        type = "select",
        name = L["Action List"],
        desc = L["Select the action list to view or modify."],
        order = 1,
        width = 2.7,
        values = function ()
            local v = {}

            local p = rawget( Rekili.DB.profile.packs, pack )

            for k in pairs( p.lists ) do
                local err = false

                if Rekili.Scripts and Rekili.Scripts.DB then
                    local scriptHead = "^" .. pack .. ":" .. k .. ":"
                    for key, script in pairs( Rekili.Scripts.DB ) do
                        if key:match( scriptHead ) and script.Error then
                            err = true
                            break
                        end
                    end
                end

                if err then
                    v[ k ] = "|cFFFF0000" .. k .. "|r"
                elseif k == 'precombat' or k == 'default' then
                    v[ k ] = "|cFF00B4FF" .. k .. "|r"
                else
                    v[ k ] = k
                end
            end

            return v
        end,
    }

    args.newListBtn = {
        type = "execute",
        name = "",
        desc = L["Create a New Action List"],
        order = 1.1,
        width = 0.15,
        image = "Interface\\AddOns\\Rekili\\Textures\\GreenPlus",
        imageHeight = 20,
        imageWidth = 20,
        func = function ()
            packControl.makingNew = true
        end,
    }

    args.delListBtn = {
        type = "execute",
        name = "",
        desc = L["Delete this Action List"],
        order = 1.2,
        width = 0.15,
        image = RedX,
        imageHeight = 20,
        imageWidth = 20,
        -- AceConfig passes the same info table back when the player confirms.
        confirm = function( info )
            info.deleteList = Rekili.DB.profile.packs[ pack ].lists[ packControl.listName ]
            return L["Delete this action list?"]
        end,
        disabled = function () return packControl.listName == "default" or packControl.listName == "precombat" end,
        func = function( info )
            local p = rawget( Rekili.DB.profile.packs, pack )
            if not p or not info.deleteList or info.deleteList ~= p.lists[ packControl.listName ] then return end
            p.lists[ packControl.listName ] = nil
            if p.rotationChanges then p.rotationChanges[ packControl.listName ] = nil end
            if p.rotationEmpty then p.rotationEmpty[ packControl.listName ] = nil end
            Rekili:LoadScripts()
            Rekili:ReviewPacks() -- the new lists and entries active now, not when the options close
            packControl.listName = "default"
        end,
    }

    args.lineBreak = {
        type = "description",
        name = "",
        width = "full",
        order = 1.9
    }
end

local function actionTitle( key )
    if not key then return L["Unassigned"], true end
    if not Registry.Abilities()[ key ] then return key, true end

    local slot = key == "trinket1" or key == "trinket2" or key == "main_hand"
    local action = slot and "actual_" .. key or key
    local disabled = Registry.IsDisabled( action, true )
    local label = AbilityLabel( action )
    if label and not slot then label = label:match( "|t (.+)$" ) end
    local ability = Registry.Abilities()[ action ]
    return label or ability and ability.name or key, disabled
end

-- A caption replaces the entire generated description, including any criteria or missing-reference warning.
local function entryDescription( entry, lists )
    if entry.caption and entry.caption:len() > 0 then return entry.caption end

    local desc, warning
    if entry.action == "variable" then
        if entry.op == "reset" then
            desc = format( L["reset |cff00ccff%s|r"], entry.var_name or L["unassigned"] )
        elseif entry.op == "default" then
            desc = format( L["|cff00ccff%s|r default = |cffffd100%s|r"], entry.var_name or L["unassigned"], entry.value or "0" )
        elseif entry.op == "set" or entry.op == "setif" then
            desc = format( L["set |cff00ccff%s|r = |cffffd100%s|r"], entry.var_name or L["unassigned"], entry.value or L["nothing"] )
        else
            desc = format( "%s |cff00ccff%s|r (|cffffd100%s|r)", entry.op or "set", entry.var_name or L["unassigned"], entry.value or L["nothing"] )
        end
    elseif entry.action == "call_action_list" or entry.action == "run_action_list" then
        if entry.list_name and rawget( lists, entry.list_name ) then
            desc = "|cff00ccff" .. entry.list_name .. "|r"
        else
            desc, warning = L["|cff00ccff(not set)|r"], true
        end
    elseif entry.action == "cancel_buff" or entry.action == "cancel_action" then
        local key, target
        if entry.action == "cancel_buff" then
            key = entry.buff_name
            target = key and Registry.Auras()[ key ]
        else
            key = entry.action_name
            target = key and Registry.Abilities()[ key ]
        end
        if target then
            desc = "|cff00ccff" .. target.name .. "|r"
        else
            desc = key and L["|cff00ccff(not found)|r"] or L["|cff00ccff(not set)|r"]
            warning = true
        end
    end

    if entry.criteria and entry.criteria:len() > 0 then
        desc = desc and format( L["%s, if |cffffd100%s|r"], desc, entry.criteria ) or "|cffffd100" .. entry.criteria .. "|r"
    end
    return desc, warning
end

local function entryLabels( pack )
    local labels = {}
    local data = rawget( Rekili.DB.profile.packs, pack )
    local list = rawget( data.lists, packControl.listName )
    if not list then return labels end

    local prefix = pack .. ":" .. packControl.listName .. ":"
    for i, entry in ipairs( list ) do
        local action, disabled = actionTitle( entry.action )
        local script = Rekili.Scripts.DB[ prefix .. i ]
        local desc, missing = entryDescription( entry, data.lists )
        local warning = disabled or missing or script and script.Error
        local color = not entry.enabled and "|cFF808080" or warning and "|cFFFF0000" or "|cFFFFD100"
        local text = color .. i .. ".|r " .. action
        if desc then text = text .. " - |cFFFFD100" .. desc:gsub( "[\r\n]", "" ) .. "|r" end
        labels[ format( "%04d", i ) ] = text
    end
    return labels
end

local function addEntrySelector( args, pack )
    args.actionID = {
        type = "select",
        name = L["Entry"],
        desc = L["Select the entry to modify in this action list.\n\n" ..
            "Entries in red are disabled, have no action set, have a conditional error, or use actions that are disabled/toggled off."],
        order = 2,
        width = 2.4,
        values = function () return entryLabels( pack ) end,
        hidden = function ()
            return packControl.makingNew == true
        end,
    }
end

-- Custom priorities also need the rotation editor's change tracking. The built-in path swaps compiled scripts.
local function moveEntry( pack, delta )
    local p = rawget( Rekili.DB.profile.packs, pack )
    local list, index = packControl.listName, tonumber( packControl.actionID )
    if not p.builtIn then
        local moved = ns.RotationEditor.Move( pack, list, index, delta )
        if moved then packControl.actionID = format( "%04d", moved ) end
        return
    end

    local entries, target = p.lists[ list ], index + delta
    local entry = remove( entries, index )
    insert( entries, target, entry )
    packControl.actionID = format( "%04d", target )
    local prefix = format( "%s:%s:", pack, list )
    scripts:SwapScripts( prefix .. index, prefix .. target )
end

local function moveButton( pack, delta )
    return {
        type = "execute",
        name = "",
        image = ns.MenuIcon( delta < 0 and "WhiteUp" or "WhiteDown" ),
        imageHeight = 20,
        imageWidth = 20,
        width = 0.15,
        order = delta < 0 and 2.1 or 2.2,
        func = function () moveEntry( pack, delta ) end,
        disabled = function ()
            local index = tonumber( packControl.actionID )
            if delta < 0 then return index == 1 end
            local entries = rawget( Rekili.DB.profile.packs, pack ).lists[ packControl.listName ]
            return not entries or index == #entries
        end,
        hidden = function () return packControl.makingNew end,
    }
end

local function addEntryButtons( args, pack )
    args.moveUpBtn = moveButton( pack, -1 )
    args.moveDownBtn = moveButton( pack, 1 )

    args.newActionBtn = {
        type = "execute",
        name = "",
        image = "Interface\\AddOns\\Rekili\\Textures\\GreenPlus",
        imageHeight = 20,
        imageWidth = 20,
        width = 0.15,
        order = 2.3,
        func = function()
            local data = rawget( Rekili.DB.profile.packs, pack )
            if data then
                if data.rotationEmpty and data.rotationEmpty[ packControl.listName ] then
                    if #ns.RotationEditor.Rows( pack, packControl.listName ) == 0 then
                        data.lists[ packControl.listName ][ 1 ] = nil
                    end
                    data.rotationEmpty[ packControl.listName ] = nil
                end
                insert( data.lists[ packControl.listName ], { {} } )
                packControl.actionID = format( "%04d", #data.lists[ packControl.listName ] )
            else
                packControl.actionID = "0001"
            end
        end,
        hidden = function () return packControl.makingNew end,
    }

    args.delActionBtn = {
        type = "execute",
        name = "",
        image = RedX,
        imageHeight = 20,
        imageWidth = 20,
        width = 0.15,
        order = 2.4,
        confirm = function( info )
            local list = Rekili.DB.profile.packs[ pack ].lists[ packControl.listName ]
            info.deleteEntry = list and list[ tonumber( packControl.actionID ) ]
            return L["Delete this entry?"]
        end,
        func = function( info )
            local id = tonumber( packControl.actionID )
            local p = rawget( Rekili.DB.profile.packs, pack )
            local list = p and p.lists[ packControl.listName ]
            if not list or #list < 2 or not info.deleteEntry or info.deleteEntry ~= list[ id ] then return end

            if not p.builtIn then
                if ns.RotationEditor.Remove( pack, packControl.listName, id ) then
                    packControl.actionID = format( "%04d", math.min( id, #p.lists[ packControl.listName ] ) )
                end
                return
            end
            remove( p.lists[ packControl.listName ], id )

            if not p.lists[ packControl.listName ][ id ] then
                id = id - 1
                packControl.actionID = format( "%04d", id )
            end
            if not p.lists[ packControl.listName ][ id ] then packControl.actionID = "zzzzzzzzzz" end

            Rekili:LoadScripts()
            Rekili:ReviewPacks() -- the new lists and entries active now, not when the options close
        end,
        disabled = function ()
            local p = rawget( Rekili.DB.profile.packs, pack )
            return not p.lists[ packControl.listName ] or #p.lists[ packControl.listName ] < 2
        end,
        hidden = function () return packControl.makingNew end,
    }
end

local function addCreationFields( args, pack )
    args.newListGroup = {
        type = "group",
        inline = true,
        name = "",
        order = 2,
        hidden = function ()
            return not packControl.makingNew
        end,
        args = {
            newListName = {
                type = "input",
                name = L["List Name"],
                order = 1,
                validate = function( info, val )
                    local p = rawget( Rekili.DB.profile.packs, pack )

                    if val:len() < 2 then return L["Action list names should be at least 2 characters in length."]
                    elseif rawget( p.lists, val ) then return L["There is already an action list by that name."]
                    elseif val:find( "[^a-zA-Z0-9_]" ) then return L["Only alphanumeric characters and underscores can be used in list names."] end
                    return true
                end,
                width = 3,
            },

            lineBreak = {
                type = "description",
                name = "",
                order = 1.1,
                width = "full"
            },

            createList = {
                type = "execute",
                name = L["Add List"],
                disabled = function() return packControl.newListName == nil end,
                func = function ()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    p.lists[ packControl.newListName ] = { {} }
                    packControl.listName = packControl.newListName
                    packControl.makingNew = false

                    packControl.actionID = "0001"
                    packControl.newListName = nil

                    Rekili:LoadScript( pack, packControl.listName, 1 )
                end,
                width = 1,
                order = 2,
            },

            cancel = {
                type = "execute",
                name = L["Cancel"],
                func = function ()
                    packControl.makingNew = false
                end,
            }
        }
    }

    args.newActionGroup = {
        type = "group",
        inline = true,
        name = "",
        order = 3,
        hidden = function ()
            return packControl.makingNew or packControl.actionID ~= "zzzzzzzzzz"
        end,
        args = {
            createEntry = {
                type = "execute",
                name = L["Create New Entry"],
                order = 1,
                func = function ()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    insert( p.lists[ packControl.listName ], {} )
                    packControl.actionID = format( "%04d", #p.lists[ packControl.listName ] )
                end,
            }
        }
    }
end

function Packs.Lists( pack )
    local args = {}
    addListSelector( args, pack )
    addEntrySelector( args, pack )
    addEntryButtons( args, pack )
    Packs.AddActionFields( args, pack )
    addCreationFields( args, pack )
    return {
        type = "group",
        childGroups = "select",
        name = ns.MenuTag( "Priorities" ) .. " " .. L["Action Lists"],
        desc = L["Action Lists are used to determine which abilities should be used at what time."],
        order = 3,
        args = args,
        plugins = {},
    }
end
