-- Fields and storage rules for the selected action. The containing list owns navigation and row order.
local addon, ns = ...
local Rekili = _G[ addon ]
local L = ns.L
local Registry = Rekili.Engine.Registry
local Packs = ns.PackOptions
local packControl, PackAt = Packs.control, Packs.PackAt
local AbilityList = ns.RotationEditor.Actions
local scripts = Rekili.Scripts
local insert, sort, format = table.insert, table.sort, string.format
local formatKey = ns.formatKey

local windowLine = { window = true, open_window = true, close_window = true, sequence = true, strict_sequence = true,
    call_action_list = true, run_action_list = true,
    restart_sequence = true }

function ns.RotationEditor.ReloadRow( pack, list, index, changedAction )
    local row = Rekili.DB.profile.packs[ pack ].lists[ list ][ index ]
    if changedAction or list == "windows" or windowLine[ row.action ] or not scripts.PackInfo[ pack ] then
        Rekili:LoadScripts()
    else
        Rekili:LoadScript( pack, list, index )
    end
end

local nameMap = {
    call_action_list = "list_name",
    run_action_list = "list_name",
    variable = "var_name",
    open_window = "window_name",
    close_window = "window_name",
    op = "op"
}

local defaultNames = {
    list_name = "default",
    var_name = "unnamed_var",
}

local toggleToNumber = {
    cycle_targets = true,
    for_next = true,
    max_energy = true,
    only_cwc = true,
    strict = true,
    use_off_gcd = true,
    use_while_casting = true
}

-- the file ID an icon= value names (a bare number as given, a path resolved), nil if the client has none
local function iconFileID( v )
    local id = tonumber( v ) or ns.Facade.GetFileIDFromPath( tostring( v ) )
    if ns.Facade.issecretvalue( id ) then return nil end
    return id
end

local GetListEntry

-- the label and icon fields sit with the caption, hidden where it is (a pseudo-ability has no icon to mark)
local function hideNoAbility( pack )
    local e = GetListEntry( pack )
    local ability = e.action and Registry.Abilities()[ e.action ]
    return not ability or ( ability.id < 0 and ability.id > -10 )
end

function GetListEntry( pack )
    local entry = rawget( Rekili.DB.profile.packs, pack )

    if rawget( entry.lists, packControl.listName ) == nil then
        packControl.listName = "default"
    end

    if entry then entry = entry.lists[ packControl.listName ] else return end

    if rawget( entry, tonumber( packControl.actionID ) ) == nil then
        packControl.actionID = "0001"
    end

    local listPos = tonumber( packControl.actionID )
    if entry and listPos > 0 then entry = entry[ listPos ] else return end

    return entry
end

function Rekili:GetActionOption( info )
    local n = #info
    local pack, option = info[ PackAt( info ) ], info[ n ]

    if rawget( self.DB.profile.packs[ pack ].lists, packControl.listName ) == nil then
        packControl.listName = "default"
    end

    local actionID = tonumber( packControl.actionID )
    local data = self.DB.profile.packs[ pack ].lists[ packControl.listName ]

    if option == 'position' then return actionID
    elseif option == 'newListName' then return packControl.newListName end

    if not data then return end

    if not data[ actionID ] then
        actionID = 1
        packControl.actionID = "0001"
    end
    data = data[ actionID ]
    if not data then return end

    if option == "inputName" or option == "selectName" then
        option = nameMap[ data.action ]
        if not data[ option ] then data[ option ] = defaultNames[ option ] end
    end

    if option == "op" and not data.op then return "set" end

    if option == "potion" then
        if not data.potion then return "default" end
        if not Registry.PotionList()[ data.potion ] then
            return Registry.Potions()[ data.potion ] and Registry.Potions()[ data.potion ].key or data.potion
        end
    end

    if toggleToNumber[ option ] then return data[ option ] == 1 end
    if option == "focus" then return data.focus or 0 end
    return data[ option ]
end

-- Options to nil if val is false.
local review_options = {
    enable_moving = 1,
    line_cd = 1,
    only_cwc = 1,
    strict = 1,
    strict_if = 1,
    use_off_gcd = 1,
    use_while_casting = 1
}

function Rekili:SetActionOption( info, val )
    local n = #info
    local pack, option = info[ PackAt( info ) ], info[ n ]

    local actionID = tonumber( packControl.actionID )
    local p = self.DB.profile.packs[ pack ]
    local data = p.lists[ packControl.listName ]

    if option == 'newListName' then
        packControl.newListName = val:trim()
        return
    end

    if not data then return end
    data = data[ actionID ]
    if not data then return end

    if option == "inputName" or option == "selectName" then option = nameMap[ data.action ] end

    if toggleToNumber[ option ] then
        if review_options[ option ] and not val then val = nil
        else val = val and 1 or 0 end
    end
    if option == "focus" and val == 0 then val = nil end -- tier 0 is off
    if type( val ) == 'string' then
        val = val:trim()
        if val:len() == 0 then val = nil end
    end

    if option == "caption" and val then
        val = val:gsub( "||", "|" )
    end

    local changedAction = option == "action" and data.action ~= val
    if not p.builtIn and data[ option ] ~= val then
        if p.rotationEmpty then p.rotationEmpty[ packControl.listName ] = nil end
        if option == "criteria" then
            return ns.RotationEditor.SetCriteria( pack, packControl.listName, actionID, val or "" )
        elseif changedAction and p.rotationChanges then
            ns.RotationEditor.Rows( pack, packControl.listName )
        end
    end
    data[ option ] = val
    if changedAction and p.rotationChanges then ns.RotationEditor.SaveOriginals( p, packControl.listName ) end

    if option == "use_while_casting" and not val then
        data.use_while_casting = nil
    end

    -- a window or sequence line, or the `windows` list, changes what the priority declares: a full load checks the
    -- windows again (Scripts.lua CheckWindows)
    ns.RotationEditor.ReloadRow( pack, packControl.listName, actionID, option == "action" )

    if option == "enabled" then
        Rekili:UpdateDisplayVisibility()
    end
end

-- The legacy equipment aliases, when supplied, override both the menu label and its sort key.
local function slotOverride( key )
    if key == "trinket1" then return actual_trinket1 end
    if key == "trinket2" then return actual_trinket2 end
    if key == "main_hand" then return actual_main_hand end
end

local function sortName( key )
    local name = slotOverride( key ) or Registry.Abilities()[ key ].name
    if name ~= nil and type( name.name ) == "string" then return name.name end
    return name
end

local function addActionFields( args, pack )
    args.enabled = {
        type = "toggle",
        name = L["Enabled"],
        desc = L["If disabled, this entry will not be shown even if its criteria are met."],
        order = 3.0,
        width = "full",
    }

    args.action = {
        type = "select",
        name = L["Action"],
        desc = L["Select the action that will be recommended when this entry's criteria are met."],
        values = function()
            local labels = AbilityList()
            for key, label in pairs( labels ) do
                labels[ key ] = slotOverride( key ) or label
            end
            return labels
        end,
        sorting = function()
            local list = {}
            for key in pairs( AbilityList() ) do insert( list, key ) end
            sort( list, function( a, b ) return sortName( a ) < sortName( b ) end )
            return list
        end,
        order = 3.1,
        width = 1.5,
    }

    args.list_name = {
        type = "select",
        name = L["Action List"],
        values = function ()
            local e = GetListEntry( pack )
            local v = {}

            local p = rawget( Rekili.DB.profile.packs, pack )

            for k in pairs( p.lists ) do
                if k ~= packControl.listName then
                    if k == 'precombat' or k == 'default' then
                        v[ k ] = "|cFF00B4FF" .. k .. "|r"
                    else
                        v[ k ] = k
                    end
                end
            end

            return v
        end,
        order = 3.2,
        width = 1.5,
        hidden = function ()
            local e = GetListEntry( pack )
            return not ( e.action == "call_action_list" or e.action == "run_action_list" )
        end,
    }

    args.buff_name = {
        type = "select",
        name = L["Buff Name"],
        order = 3.2,
        width = 1.5,
        desc = L["Specify the buff to remove."],
        values = Registry.AuraList(),
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= "cancel_buff"
        end,
    }

    args.window_name = {
        type = "select",
        name = L["Window Name"],
        order = 3.2,
        width = 1.5,
        desc = L["Specify the rotation window to open or close."],
        values = function ()
            local v = {}
            for k, w in pairs( Registry.Windows() ) do
                if not w.unlisted then v[ k ] = k end -- unlisted: the class's own bookkeeping
            end
            return v
        end,
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= "open_window" and e.action ~= "close_window"
        end,
    }

    args.action_name = {
        type = "select",
        name = L["Action Name"],
        order = 3.2,
        width = 1.5,
        desc = L["Specify the action to cancel; the result is that the addon will allow the channel to be removed immediately."],
        values = AbilityList(),
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= "cancel_action"
        end,
    }

    args.potion = {
        type = "select",
        name = L["Potion"],
        order = 3.2,
        values = Registry.PotionList(),
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= "potion"
        end,
        width = 1.5,
    }

    args.sec = {
        type = "input",
        name = L["Seconds"],
        order = 3.2,
        width = 1.5,
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= "wait"
        end,
    }

    args.max_energy = {
        type = "toggle",
        name = L["Max Energy"],
        order = 3.2,
        width = 1.5,
        desc = L["When checked, this entry waits until the player has enough energy for the ability's full bonus from extra energy."],
        hidden = function ()
            -- shown where the entry's ability declares the extra it converts (pack data)
            local a = Registry.Abilities()[ GetListEntry( pack ).action ]
            return not ( a and ( rawget( a, "excess_cap" ) ~= nil or a.funcs and a.funcs.excess_cap ) )
        end,
    }
end

local function addDisplayFields( args, pack )
    args.displayHeader = {
        type = "header",
        name = L["Display"],
        order = 3.7,
        hidden = function() return hideNoAbility( pack ) end,
    }

    args.lb00 = {
        type = "description",
        name = "",
        order = 3.201,
        width = "full",
    }

    args.caption = {
        type = "input",
        name = L["Caption"],
        desc = L["Captions are |cFFFF0000very|r short descriptions that can appear on the icon of a recommended ability.\n\n" ..
            "This can be useful for understanding why an ability was recommended at a particular time.\n\n" ..
            "Requires Captions to be enabled on each display."],
        order = 3.71,
        width = 1.5,
        validate = function( info, val )
            val = val:trim()
            val = val:gsub( "||", "|" ):gsub( "|T.-:0|t", "" ) -- Don't count icons.
            if val:len() > 20 then return L["Caption text should be 20 characters or less."] end
            return true
        end,
        hidden = function()
            local e = GetListEntry( pack )
            local ability = e.action and Registry.Abilities()[ e.action ]

            return not ability or ( ability.id < 0 and ability.id > -10 )
        end,
    }

    args.label = {
        type = "input",
        name = L["Label"],
        desc = L["Text shown on the recommendation while the Label Condition (if any) holds, e.g. a downranking note."],
        order = 3.72,
        width = 1.5,
        hidden = function() return hideNoAbility( pack ) end,
    }

    args.label_if = {
        type = "input",
        name = L["Label Condition"],
        desc = L["If entered, the Label shows only while this is true."],
        order = 3.73,
        width = "full",
        multiline = 2,
        dialogControl = "RekiliCustomEditor",
        arg = function( info )
            return Rekili.Engine.Evaluate( pack, packControl.listName, tonumber( packControl.actionID ), "label_if", {} )
        end,
        hidden = function() return hideNoAbility( pack ) end,
    }

    args.icon = {
        type = "input",
        name = L["Icon"],
        desc = L["A texture file ID or path to show on the recommendation in place of the ability's icon while the Icon Condition (if any) holds. A path is resolved when the list loads; a bare file ID is not checked."],
        order = 3.74,
        width = 1.5,
        hidden = function() return hideNoAbility( pack ) end,
    }

    args.iconPreview = {
        type = "description",
        name = function()
            local v = GetListEntry( pack ).icon
            if v and not iconFileID( v ) then return L["Not a texture file; this line's icon is not overridden."] end
            return ""
        end,
        image = function()
            local v = GetListEntry( pack ).icon
            return v and iconFileID( v ) or nil
        end,
        imageWidth = 24,
        imageHeight = 24,
        order = 3.75,
        width = 1.5,
        hidden = function() return hideNoAbility( pack ) or not GetListEntry( pack ).icon end,
    }

    args.icon_if = {
        type = "input",
        name = L["Icon Condition"],
        desc = L["If entered, the Icon shows only while this is true."],
        order = 3.76,
        width = "full",
        multiline = 2,
        dialogControl = "RekiliCustomEditor",
        arg = function( info )
            return Rekili.Engine.Evaluate( pack, packControl.listName, tonumber( packControl.actionID ), "icon_if", {} )
        end,
        hidden = function() return hideNoAbility( pack ) end,
    }
end

local function addConditions( args, pack )
    args.condHeader = {
        type = "header",
        name = L["Condition"],
        order = 3.204,
    }

    args.description = {
        type = "input",
        name = L["Description"],
        desc = L["This allows you to provide text that explains this entry, which will show when you Pause and mouseover the ability to see " ..
            "why this entry was recommended."],
        order = 3.205,
        width = "full",
    }

    args.lb01 = {
        type = "description",
        name = "",
        order = 3.21,
        width = "full"
    }

    args.var_name = {
        type = "input",
        name = L["Variable Name"],
        order = 3.3,
        width = 1.5,
        desc = L["Specify a name for this variable.  Variables must be lowercase with no spaces or symbols aside from the underscore."],
        validate = function( info, val )
            if val:len() < 3 then return L["Variables must be at least 3 characters in length."] end

            local check = formatKey( val )
            if check ~= val then return L["Invalid characters entered.  Try again."] end

            return true
        end,
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= "variable"
        end,
    }

    args.op = {
        type = "select",
        name = L["Operation"],
        values = {
            add = L["Add Value"],
            ceil = L["Ceiling of Value"],
            default = L["Set Default Value"],
            div = L["Divide Value"],
            floor = L["Floor of Value"],
            max = L["Maximum of Values"],
            min = L["Minimum of Values"],
            mod = L["Modulo of Value"],
            mul = L["Multiply Value"],
            pow = L["Raise Value to X Power"],
            reset = L["Reset to Default"],
            set = L["Set Value"],
            setif = L["Set Value If..."],
            sub = L["Subtract Value"],
        },
        order = 3.31,
        width = 1.5,
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= "variable"
        end,
    }

    args.modPooling = {
        type = "group",
        inline = true,
        name = "",
        order = 3.5,
        args = {
            for_next = {
                type = "toggle",
                name = function ()
                    local n = tonumber( packControl.actionID ) + 1
                    local e = Rekili.DB.profile.packs[ pack ].lists[ packControl.listName ][ n ]

                    local ability = e and e.action and Registry.Abilities()[ e.action ]
                    ability = ability and ability.name or L["Not Set"]

                    return format( L["Pool for Next Entry (%s)"], ability )
                end,
                desc = L["If checked, the addon will pool resources until the next entry has enough resources to use."],
                order = 5,
                width = 1.5,
                hidden = function ()
                    local e = GetListEntry( pack )
                    return e.action ~= "pool_resource"
                end,
            },

            wait = {
                type = "input",
                name = L["Pooling Time"],
                -- (fable-eng3-decision.md Q2, reading D) parsed and kept, no effect: every update is a fresh walk
                desc = L["Kept with the line and in exports, but it has no effect here: the entries below this one wait while its conditions are true, " ..
                    "and are shown from the time they stop being true."],
                order = 6,
                width = 1.5,
                multiline = 3,
                hidden = function ()
                    local e = GetListEntry( pack )
                    return e.action ~= "pool_resource" or e.for_next == 1
                end,
            },

            extra_amount = {
                type = "input",
                name = L["Extra Pooling"],
                desc = L["Specify the amount of extra resources to pool in addition to what is needed for the next entry."],
                order = 6,
                width = 1.5,
                hidden = function ()
                    local e = GetListEntry( pack )
                    return e.action ~= "pool_resource" or e.for_next ~= 1
                end,
            },
        },
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= 'pool_resource'
        end,
    }

    args.criteria = {
        type = "input",
        name = L["Conditions"],
        desc = L["Specify Conditions that must be met for this action to be recommended or used in generating recommendations."],
        order = 3.6,
        width = "full",
        multiline = 6,
        dialogControl = "RekiliCustomEditor",
        arg = function( info )
            return Rekili.Engine.Evaluate( pack, packControl.listName, tonumber( packControl.actionID ), nil, {} )
        end,
    }

    args.value = {
        type = "input",
        name = L["Value"],
        desc = L["Provide the value to store (or calculate) when this variable is invoked.\n\n"
            .. "If Conditions are provided, this value is set when Conditions are met."],
        order = 3.61,
        width = "full",
        multiline = 3,
        dialogControl = "RekiliCustomEditor",
        arg = function( info )
            return Rekili.Engine.Evaluate( pack, packControl.listName, tonumber( packControl.actionID ), "value", {} )
        end,
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= "variable" or e.op == "reset" or e.op == "ceil" or e.op == "floor"
        end,
    }

    args.value_else = {
        type = "input",
        name = L["Value when Conditions are Not Met"],
        desc = L["Provide the value to store (or calculate) if Conditions are not met."],
        order = 3.62,
        width = "full",
        multiline = 3,
        dialogControl = "RekiliCustomEditor",
        arg = function( info )
            return Rekili.Engine.Evaluate( pack, packControl.listName, tonumber( packControl.actionID ), "value_else", {} )
        end,
        hidden = function ()
            local e = GetListEntry( pack )
            return e.action ~= "variable" or e.op == "reset" or e.op == "ceil" or e.op == "floor"
        end,
    }
end

local function addModifiers( args, pack )
    args.showModifiers = {
        type = "toggle",
        name = L["Show Unused Modifiers (if applicable)"],
        desc = L["If checked, additional modifiers that are not currently used by this entry."],
        order = 999,
        width = "full",
        hidden = function ()
            local e = GetListEntry( pack )
            local ability = e.action and Registry.Abilities()[ e.action ]

            return not ability -- or ( ability.id < 0 and ability.id > -100 )
        end,
    }

    args.modCycle = {
        type = "group",
        inline = true,
        name = "",
        order = 21,
        args = {
            cycle_targets = {
                type = "toggle",
                name = L["Cycle Targets"],
                desc = L["If checked, the addon will check each available target and show whether to switch targets."],
                order = 1,
                width = "single",
            },

            max_cycle_targets = {
                type = "input",
                name = L["Max Cycle Targets"],
                desc = L["If cycle targets is checked, the addon will check up to the specified number of targets."],
                order = 2,
                width = "double",
                disabled = function( info )
                    local e = GetListEntry( pack )
                    return e.cycle_targets ~= 1
                end,
            }
        },
        hidden = function ()
            local e = GetListEntry( pack )
            local ability = e.action and Registry.Abilities()[ e.action ]

            return not e.cycle_targets and
                not e.max_cycle_targets and
                not packControl.showModifiers or ( not ability or ( ability.id < 0 and ability.id > -100 ) )
        end,
    }

    args.modMoving = {
        type = "group",
        inline = true,
        name = "",
        order = 22,
        args = {
            enable_moving = {
                type = "toggle",
                name = L["Check Movement"],
                desc = L["If checked, this entry can only be recommended when your character movement matches the setting."],
                order = 1,
            },

            moving = {
                type = "select",
                name = L["Movement"],
                desc = L["If set, this entry can only be recommended when your movement matches the setting."],
                order = 2,
                width = "double",
                values = {
                    [0]  = L["Stationary"],
                    [1]  = L["Moving"]
                },
                disabled = function( info )
                    local e = GetListEntry( pack )
                    return not e.enable_moving
                end,
            }
        },
        hidden = function ()
            local e = GetListEntry( pack )
            local ability = e.action and Registry.Abilities()[ e.action ]

            return not e.enable_moving and
                not packControl.showModifiers or ( not ability or ( ability.id < 0 and ability.id > -100 ) )
        end,
    }

    args.modAsyncUsage = {
        type = "group",
        inline = true,
        name = "",
        order = 22.1,
        args = {
            use_off_gcd = {
                type = "toggle",
                name = L["Use Off GCD"],
                desc = L["If checked, this entry can be checked even if the global cooldown (GCD) is active."],
                order = 1,
                width = 0.99,
            },
            use_while_casting = {
                type = "toggle",
                name = L["Use While Casting"],
                desc = L["If checked, this entry can be checked even if you are already casting or channeling."],
                order = 2,
                width = 0.99
            },
            only_cwc = {
                type = "toggle",
                name = L["During Channel"],
                desc = L["If checked, this entry can only be used if you are channeling another spell."],
                order = 3,
                width = 0.99
            },
            focus = {
                type = "range",
                name = L["Focus Tier"],
                desc = L["Timeline style: 0 is off; a tier (1 highest) makes this entry a focus candidate. When it is predicted within the focus horizon it takes the Now circle; the lowest tier wins, then the soonest."],
                order = 4,
                width = 0.99,
                min = 0,
                softMax = 5,
                max = 99,
                step = 1
            }
        },
        hidden = function ()
            local e = GetListEntry( pack )
            local ability = e.action and Registry.Abilities()[ e.action ]

            return not e.use_off_gcd and
                not e.use_while_casting and
                not e.only_cwc and
                not e.focus and
                not packControl.showModifiers or ( not ability or ( ability.id < 0 and ability.id > -100 ) )
        end,
    }

    args.modCooldown = {
        type = "group",
        inline = true,
        name = "",
        order = 23,
        args = {

            line_cd = {
                type = "input",
                name = L["Entry Cooldown"],
                desc = L["If set, this entry cannot be recommended unless this time has passed since the last time the ability was used."],
                order = 1,
                width = "full",
            },
        },
        hidden = function ()
            local e = GetListEntry( pack )
            local ability = e.action and Registry.Abilities()[ e.action ]

            return not e.line_cd and
                not packControl.showModifiers or ( not ability or ( ability.id < 0 and ability.id > -100 ) )
        end,
    }

    args.modAPL = {
        type = "group",
        inline = true,
        name = "",
        order = 24,
        args = {
            strict = {
                type = "toggle",
                name = L["Test Conditions Immediately"],
                desc = L["If checked, the Conditions (above) must be met immediately for this action to be recommended or used."],
                order = 1,
                width = "full",
            },
            strict_if = {
                type = "input",
                name = L["Additional Immediate Criteria"],
                desc = L["If entered, these Immediate Criteria must be met before the Conditions above will be tested."],
                multiline = 3,
                dialogControl = "RekiliCustomEditor",
                arg = function( info )
                    return Rekili.Engine.Evaluate( pack, packControl.listName, tonumber( packControl.actionID ), "strict_if", {} )
                end,
                order = 2,
                width = "full",
            }
        },
        hidden = function ()
            local e = GetListEntry( pack )
            local ability = e.action and Registry.Abilities()[ e.action ]

            return not e.strict and
                not e.strict_if and
                not packControl.showModifiers or ( not ability or not ( ability.key == "call_action_list" or ability.key == "run_action_list" ) )
        end,
    }
end

-- AceConfig dispatches by the flat option path. Keep fields from each section at the same depth.
function Packs.AddActionFields( args, pack )
    addActionFields( args, pack )
    addConditions( args, pack )
    addDisplayFields( args, pack )
    addModifiers( args, pack )
end
