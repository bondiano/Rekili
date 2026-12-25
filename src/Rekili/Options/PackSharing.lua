-- Priority sharing has its own import draft, independent of the list and entry selected in the editor.
local addon, ns = ...
local Rekili = _G[ addon ]
local L = ns.L
local Registry = Rekili.Engine.Registry
local Packs = ns.PackOptions
local MenuTag, MenuIcon = ns.MenuTag, ns.MenuIcon
local format, insert, wipe = string.format, table.insert, table.wipe
local SerializeActionPack, DeserializeActionPack = Rekili.SerializeActionPack, Rekili.DeserializeActionPack

local shareDB = {
    actionPack = "",
    packName = "",
    export = "",

    import = "",
    imported = {},
    importStage = 0
}

function Rekili:GetPackShareOption( info )
    local n = #info
    local option = info[ n ]

    return shareDB[ option ]
end

function Rekili:SetPackShareOption( info, val, v2, v3, v4 )
    local n = #info
    local option = info[ n ]

    if type(val) == 'string' then val = val:trim() end

    shareDB[ option ] = val

    if option == "actionPack" and rawget( Rekili.DB.profile.packs, shareDB.actionPack ) then
        shareDB.export = SerializeActionPack( shareDB.actionPack )
    else
        shareDB.export = ""
    end
end

local function resetImport()
    shareDB.import = ""
    shareDB.imported = {}
    shareDB.importStage = 0
end

local function importInput()
    return {
        type = "group",
        name = "",
        inline = true,
        order = 1,
        args = {
            guide = {
                type = "description",
                name = L["|cFFFF0000No support is offered for custom or imported priorities from elsewhere.|r\n\n" ..
                        "|cFF00CCFFThe default priorities included within the addon are kept up to date, are compatible with your character, and do not require additional changes.|r\n\n" ..
                        "Paste a Priority import string in the box below to begin."],
                order = 1,
                width = "full",
                fontSize = "medium",
            },

            separator = {
                type = "header",
                name = L["Import String"],
                order = 1.5,
            },

            importString = {
                type = "input",
                name = L["Import String"],
                get = function () return shareDB.import end,
                set = function( info, val )
                    val = val:trim()
                    shareDB.import = val
                end,
                order = 3,
                multiline = 5,
                width = "full",
            },

            btnSeparator = {
                type = "header",
                name = L["Import"],
                order = 4,
            },

            importBtn = {
                type = "execute",
                name = L["Import Priority"],
                order = 5,
                func = function ()
                    shareDB.imported, shareDB.error = DeserializeActionPack( shareDB.import )

                    if shareDB.error then
                        shareDB.import = L["The Import String provided could not be decompressed.\n"] .. shareDB.error
                        shareDB.error = nil
                        shareDB.imported = {}
                    else
                        shareDB.importStage = 1
                    end
                end,
                disabled = function ()
                    return shareDB.import == ""
                end,
            },
        },
        hidden = function () return shareDB.importStage ~= 0 end,
    }
end

local function importReview()
    return {
        type = "group",
        inline = true,
        name = "",
        order = 1,
        args = {
            packName = {
                type = "input",
                order = 1,
                name = L["Pack Name"],
                get = function () return shareDB.imported.name end,
                set = function ( info, val ) shareDB.imported.name = val:trim() end,
                width = "full",
            },

            packDate = {
                type = "input",
                order = 2,
                name = L["Pack Date"],
                get = function () return tostring( shareDB.imported.date ) end,
                set = function () end,
                width = "full",
                disabled = true,
            },

            packSpec = {
                type = "input",
                order = 3,
                name = L["Pack Specialization"],
                get = function ()
                    local v = shareDB.imported.payload.spec
                    local s = Registry.Specs()[ v or 0 ]
                    if s then return s.name end
                    -- another class's share key ("PALADIN:retribution"): shown as is
                    return type( v ) == "string" and v or L["No Specialization Set"]
                end,
                set = function () end,
                width = "full",
                disabled = true,
            },

            guide = {
                type = "description",
                name = function ()
                    local listNames = {}

                    for k, v in pairs( shareDB.imported.payload.lists ) do
                        insert( listNames, k )
                    end

                    table.sort( listNames )

                    local o

                    if #listNames == 0 then
                        o = L["The imported Priority has no lists included."]
                    elseif #listNames == 1 then
                        o = format( L["The imported Priority has one action list:  %s."], listNames[1] )
                    elseif #listNames == 2 then
                        o = format( L["The imported Priority has two action lists:  %s and %s."], listNames[1], listNames[2] )
                    else
                        o = L["The imported Priority has the following lists included:  "]
                        for i, name in ipairs( listNames ) do
                            if i == 1 then o = o .. name
                            elseif i == #listNames then o = format( L["%s, and %s."], o, name )
                            else o = o .. ", " .. name end
                        end
                    end

                    return o
                end,
                order = 4,
                width = "full",
                fontSize = "medium",
            },

            separator = {
                type = "header",
                name = L["Apply Changes"],
                order = 10,
            },

            apply = {
                type = "execute",
                name = L["Apply Changes"],
                order = 11,
                confirm = function ()
                    if rawget( Rekili.DB.profile.packs, shareDB.imported.name ) then
                        return format( L["You already have a \"%s\" Priority.\nOverwrite it?"], shareDB.imported.name )
                    end
                    return format( L["Create a new Priority named \"%s\" from the imported data?"], shareDB.imported.name )
                end,
                func = function ()
                    ns.ImportPack( shareDB.imported.name, shareDB.imported.payload ) -- its id
                    shareDB.imported.payload.date = shareDB.imported.date
                    shareDB.imported.payload.version = shareDB.imported.date

                    shareDB.import = ""
                    shareDB.imported = {}
                    shareDB.importStage = 2

                    Rekili:LoadScripts()
                    Rekili:ReviewPacks() -- the new lists and entries active now, not when the options close
                    Rekili:EmbedPackOptions()
                end,
            },

            reset = {
                type = "execute",
                name = L["Reset"],
                order = 12,
                func = resetImport,
            },
        },
        hidden = function () return shareDB.importStage ~= 1 end,
    }
end

local function importDone()
    return {
        type = "group",
        inline = true,
        name = "",
        order = 3,
        args = {
            note = {
                type = "description",
                name = L["Imported settings were successfully applied!\n\nClick Reset to start over, if needed."],
                order = 1,
                fontSize = "medium",
                width = "full",
            },

            reset = {
                type = "execute",
                name = L["Reset"],
                order = 2,
                func = resetImport,
            }
        },
        hidden = function () return shareDB.importStage ~= 2 end,
    }
end

local function exportSelection()
    return {
        type = "group",
        name = MenuTag( "WhiteUp" ) .. " " .. L["Export"],
        order = 2,
        args = {
            guide = {
                type = "description",
                name = L["Select a Priority pack to export."],
                order = 1,
                fontSize = "medium",
                width = "full",
            },

            actionPack = {
                type = "select",
                name = L["Priorities"],
                order = 2,
                values = function ()
                    local v = {}

                    for k, pack in pairs( Rekili.DB.profile.packs ) do
                        if pack.spec and Registry.Specs()[ pack.spec ] then
                            v[ k ] = Registry.PackLabel( k )
                        end
                    end

                    return v
                end,
                width = "full"
            },

            exportString = {
                type = "input",
                name = L["Priority Export String"],
                desc = L["Press CTRL+A to select, then CTRL+C to copy."],
                order = 3,
                get = function ()
                    if rawget( Rekili.DB.profile.packs, shareDB.actionPack ) then
                        shareDB.export = SerializeActionPack( shareDB.actionPack )
                    else
                        shareDB.export = ""
                    end
                    return shareDB.export
                end,
                set = function () end,
                width = "full",
                hidden = function () return shareDB.export == "" end,
            },
        },
    }
end

function Packs.Sharing()
    return {
        type = "group",
        icon = MenuIcon( "Shared" ),
        name = L["|cFF1EFF00Import / Export|r"],
        desc = L["Priorities can be Imported or Exported using encoded strings."],
        childGroups = "tab",
        get = 'GetPackShareOption',
        set = 'SetPackShareOption',
        order = 1001,
        args = {
            import = {
                type = "group",
                name = MenuTag( "WhiteDown" ) .. " " .. L["Import"],
                order = 1,
                args = {
                    stage0 = importInput(),
                    stage1 = importReview(),
                    stage2 = importDone(),
                },
                plugins = {},
            },
            export = exportSelection(),
        },
    }
end

local function ColorizeAPLIdentifier( key )
    local spec, list, entry, context = key:match( "^([^:]+):([^:]+):(%d+)%s+(%a+):" )
    if not spec then return key end

    return string.format(
        "|cff00ccff%s|r:|cffffd100%s|r:%s |cff888888%s|r:",
        spec, list, entry, context
    )
end

-- Opening this tab runs the stress test. The shared export selector only serializes the priority.
local function exportWithWarnings( pack )
    Rekili.PackExports = Rekili.PackExports or {}

    -- Wipe previous output for this pack.
    local exportData = {
        export = "",
        stress = "",
        linked = false,
        unrelated = false
    }
    Rekili.PackExports[ pack ] = exportData

    local export = SerializeActionPack( pack )
    exportData.export = export

    wipe( Rekili.ErrorDB )
    wipe( Rekili.ErrorKeys )

    Rekili.Scripts:LoadScripts()
    local stressTestResults = Rekili:RunStressTest()

    local output, finalOutput = {}, {}
    local lowerPack = pack:lower()
    local shadowKey   = "error in " .. lowerPack .. ":"
    local shadowLabel = "priority '" .. lowerPack .. "'"

    for _, key in ipairs( Rekili.ErrorKeys ) do
        local entry = Rekili.ErrorDB[ key ]
        if entry then
            local body = entry.text or L["|cff777777<No message provided>|r"]
            local coloredKey = ColorizeAPLIdentifier( key )

            table.insert( output, format(
                "|cff888888[%s (%dx)]|r %s\n%s",
                entry.last or "??", entry.n or 1, coloredKey, body
            ))

            local k = key:lower()
            if k:find( shadowKey, 1, true ) or k:find( shadowLabel, 1, true ) then
                exportData.linked = true
            else
                exportData.unrelated = true
            end
        end
    end

    -- 1. Stress Test
    if type( stressTestResults ) == "string" and stressTestResults ~= "" then
        table.insert( finalOutput, L["|cffa0a0ffAutomatic Stress Test:|r "] .. stressTestResults )
    end
    -- 2. Header
    if exportData.linked then
        table.insert( finalOutput, L["|cffff0000WARNING:|r There are unresolved Warnings related to this priority. Please review before exporting."] )
    elseif exportData.unrelated then
        table.insert( finalOutput, L["|cffffff00NOTICE:|r There are unresolved Warnings since reloading the UI. These may not be related to this priority."] )
    end
    -- 3. Error entries
    for _, line in ipairs( output ) do
        table.insert( finalOutput, line )
    end
    if not exportData.linked and not exportData.unrelated and #output == 0 then
        table.insert( finalOutput, L["|cff00ff00No warnings or errors detected!|r\n"] )
    end

    exportData.stress = table.concat( finalOutput, "\n\n" )
    return export
end

function Packs.Export( pack )
    return {
        type = "group",
        name = MenuTag( "WhiteUp" ) .. " " .. L["Export"],
        order = 4,
        args = {
            exportString = {
                type = "input",
                name = L["Priority Export String"],
                desc = L["Press CTRL+A to select, then CTRL+C to copy."],
                get = function() return exportWithWarnings( pack ) end,
                set = function() end,
                order = 1,
                width = "full",
            },
            stressResults = {
                type = "input",
                multiline = 20,
                name = L["Stress Test Results"],
                get = function()
                    local info = Rekili.PackExports and Rekili.PackExports[ pack ]
                    return info and info.stress or ""
                end,
                set = function() end,
                order = 2,
                width = "full",
                hidden = function()
                    local info = Rekili.PackExports and Rekili.PackExports[ pack ]
                    return not ( info and info.stress and info.stress ~= "" )
                end
            }
        },
        hidden = function()
            if Rekili.PackExports then
                Rekili.PackExports[ pack ] = nil
            end
            return false
        end
    }
end
