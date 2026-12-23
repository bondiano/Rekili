-- Per-specialization ability and equipment preferences, including the labels used by the action list editor.
local addon, ns = ...
local Rekili = _G[ addon ]
local L = ns.L
local Registry = Rekili.Engine.Registry
local Status = Rekili.Engine.Output.status
local CreateFrame, orderedPairs = ns.Facade.CreateFrame, ns.orderedPairs
local format, wipe = string.format, table.wipe
local GetCurrentSpec = ns.GetOptionsSpec

-- The built-in actions and item slots are registered with English bracketed names (Engine/Schema/Spec.lua's
-- `[Wait]`, Rekili_Shared's `[Trinket #1]`); the options translate the bracketed word where they show one.
local actionWords = {
    [ "Call Action List" ] = L["Call Action List"],
    [ "Cancel Action" ] = L["Cancel Action"],
    [ "Cancel Buff" ] = L["Cancel Buff"],
    [ "Healthstone" ] = L["Healthstone"],
    [ "Null Cooldown" ] = L["Null Cooldown"],
    [ "Pool Resource" ] = L["Pool Resource"],
    [ "Potion" ] = L["Potion"],
    [ "Run Action List" ] = L["Run Action List"],
    [ "Trinket #1" ] = L["Trinket #1"],
    [ "Trinket #2" ] = L["Trinket #2"],
    [ "Use Items" ] = L["Use Items"],
    [ "Variable" ] = L["Variable"],
    [ "Wait" ] = L["Wait"],
}

local function actionLabel( text )
    if type( text ) ~= "string" then return text end
    return ( text:gsub( "%[([^%]|]+)%]", function( word )
        local shown = actionWords[ word ]
        if shown then return "[" .. shown .. "]" end
    end ) )
end

-- Registry.AbilityList() as the options show it: the same keys, the bracketed names translated.
local function AbilityList()
    local shown = {}
    for k, v in pairs( Registry.AbilityList() ) do shown[ k ] = actionLabel( v ) end
    return shown
end

ns.RotationEditor.Actions = AbilityList

-- One entry of AbilityList(), without copying the whole list (the options look entries up once per ability).
local function AbilityLabel( key )
    return actionLabel( Registry.AbilityList()[ key ] )
end
ns.RotationEditor.ActionLabel = AbilityLabel

-- The player-facing name of an ability's toggle, as the Require Toggle dropdown lists it (the raw key when unknown).
local toggleLabels = {
    cooldowns = L["Cooldowns"], minor_cooldowns = L["Minor CDs"], defensives = L["Defensives"],
    interrupts = L["Interrupts"], potions = L["Potions"], custom1 = L["Custom 1"], custom2 = L["Custom 2"],
}

function Rekili:SetAbilityOption( info, val )
    local n = #info
    local ability, option = info[2], info[n]

    local spec = GetCurrentSpec()

    self.DB.profile.specs[ spec ].abilities[ ability ][ option ] = val
    self:ResetSpellCaches() -- a suspended prediction re-reads the preference
    if option == "toggle" then Rekili:EmbedAbilityOption( nil, ability ) end
end

function Rekili:GetAbilityOption( info )
    local n = #info
    local ability, option = info[2], info[n]

    local spec = GetCurrentSpec()

    return self.DB.profile.specs[ spec ].abilities[ ability ][ option ]
end

function Rekili:SetItemOption( info, val )
    local n = #info
    local item, option = info[2], info[n]

    local spec = GetCurrentSpec()

    self.DB.profile.specs[ spec ].items[ item ][ option ] = val
    self:ResetSpellCaches() -- a suspended prediction re-reads the preference
    if option == "toggle" then Rekili:EmbedItemOption( nil, item ) end
end

function Rekili:GetItemOption( info )
    local n = #info
    local item, option = info[2], info[n]

    local spec = GetCurrentSpec()

    return self.DB.profile.specs[ spec ].items[ item ][ option ]
end

local function RequireToggle( key, order, toggles, isItem )
    return {
        type = "select",
        name = L["Require Toggle"],
        desc = L["Specify a required toggle for this action to be used in the addon action list.  When toggled off, abilities are treated " ..
            "as unusable and the addon will pretend they are on cooldown (unless specified otherwise)."],
        width = 1.5,
        order = order,
        values = function ()
            wipe( toggles )
            toggles.none = L["None"]
            local required = Registry.Abilities()[ key ].toggle
            if isItem and not required then
                toggles.default = L["Default |cffffd100(none)|r"]
            else
                toggles.default = format( L["Default |cffffd100(%s)|r"], toggleLabels[ required ] or required or "none" )
            end
            for name, label in pairs( toggleLabels ) do toggles[ name ] = label end
            return toggles
        end,
    }
end

function Rekili:EmbedAbilityOption( db, key )
    db = db or self.Options
    if not db or not key then return end

    local ability = Registry.Abilities()[ key ]
    if not ability then return end

    local toggles = {}

    local k = AbilityLabel( ability.key )
    local v = ability.key

    if not k or not v then return end

    local useName = AbilityLabel( v ) and AbilityLabel( v ):match("|t (.+)$") or ability.name

    if not useName then
        Rekili:Error( "No name available for %s (id:%d) in EmbedAbilityOption.", ability.key or "no_id", ability.id or 0 )
        useName = ability.key or ability.id or "???"
    end

    local option = db.args.abilities.plugins.actions[ v ] or {}

    option.type = "group"
    option.name = function () return useName .. ( Registry.IsDisabled( v, true ) and "|cFFFF0000*|r" or "" ) end
    option.order = 1
    option.set = "SetAbilityOption"
    option.get = "GetAbilityOption"
    option.args = {
        disabled = {
            type = "toggle",
            name = function () return format( L["Disable %s"], ( ability.item and ability.link or k ) ) end,
            desc = function () return format( L["If checked, this ability will |cffff0000NEVER|r be recommended by the addon.  This can cause " ..
                "issues for some specializations, if other abilities depend on you using |W%s|w."], ( ability.item and ability.link or k ) ) end,
            width = 2,
            order = 1,
        },

        boss = {
            type = "toggle",
            name = L["Boss Encounter Only"],
            desc = format( L["If checked, the addon will not recommend |W%s|w unless you are in a boss fight (or encounter).  If left unchecked, |W%s|w can be recommended in any type of fight."], k, k ),
            width = 2,
            order = 1.1,
        },

        keybind = {
            type = "input",
            name = L["Override Keybind Text"],
            desc = function()
                local output = L["If specified, the addon will show this text in place of the auto-detected keybind text when recommending this ability.  "
                    .. "This can be helpful if your keybinds are detected incorrectly or is found on multiple action bars."]

                local detected = Rekili.KeybindInfo and Rekili.KeybindInfo[ ability.key ]
                if detected then
                    output = output .. "\n"

                    for page, text in pairs( detected.upper ) do
                        output = format( L["%s\n|cFFFFD100%s|r detected on action page |cFFFFD100%d."], output, text, page )
                    end
                else
                    output = output .. L["\n|cFFFFD100No keybind detected for this ability.|r"]
                end

                return output
            end,
            validate = function( info, val )
                val = val:trim()
                if val:len() > 20 then return L["Keybindings should be no longer than 20 characters in length."] end
                return true
            end,
            width = 2,
            order = 3,
        },

        toggle = RequireToggle( v, 2, toggles ),

        targetMin = {
            type = "range",
            name = L["Minimum Targets"],
            desc = format( L["If set above zero, the addon will only allow %s to be recommended, if there are at least this many detected enemies.  All other action list conditions must also be met.\nSet to zero to ignore."], k ),
            width = 1.5,
            min = 0,
            softMax = 15,
            max = 100,
            step = 1,
            order = 3.1,
        },

        targetMax = {
            type = "range",
            name = L["Maximum Targets"],
            desc = format( L["If set above zero, the addon will only allow %s to be recommended if there are this many detected enemies (or fewer).  All other action list conditions must also be met.\nSet to zero to ignore."], k ),
            width = 1.5,
            min = 0,
            max = 15,
            step = 1,
            order = 3.2,
        },

        dotCap = {
            type = "range",
            name = L["Maximum Applications"],
            desc = L["If set above zero, this ability will not be recommended when it has been applied to this number of targets (or more). If the aura is refreshable on your current target, this limit is ignored.\n\n" ..
                   "Set to zero to ignore this limit."],
            width = 1.5,
            min = 0,
            max = 100,
            step = 1,
            order = 3.25,
        },

        clash = {
            type = "range",
            name = L["Clash"],
            desc = format( L["If set above zero, the addon will pretend %s has come off cooldown this much sooner than it actually has.  " ..
                "This can be helpful when an ability is very high priority and you want the addon to prefer it over abilities that are available sooner."], k ),
            width = 3,
            min = -1.5,
            max = 1.5,
            step = 0.05,
            order = 4,
        },
    }

    db.args.abilities.plugins.actions[ v ] = option
end

local testFrame = CreateFrame( "Frame" )
testFrame.Texture = testFrame:CreateTexture()

function Rekili:EmbedAbilityOptions( db )
    db = db or self.Options
    if not db then return end

    local abilities = {}
    local toggles = {}

    for k, v in pairs( AbilityList() ) do
        local a = Registry.Abilities()[ k ]
        if a and a.id and ( a.id > 0 or a.id < -100 ) and a.id ~= Registry.GCD_SPELL and not a.item then
            abilities[ v ] = k
        end
    end

    for k, v in orderedPairs( abilities ) do
        local ability = Registry.Abilities()[ v ]
        local useName = AbilityLabel( v ) and AbilityLabel( v ):match("|t (.+)$") or ability.name

        if not useName then
            Rekili:Error( "No name available for %s (id:%d) in EmbedAbilityOptions.", ability.key or "no_id", ability.id or 0 )
            useName = ability.key or ability.id or "???"
        end

        local option = {
            type = "group",
            name = function () return useName .. ( Registry.IsDisabled( v, true ) and "|cFFFF0000*|r" or "" ) end,
            order = 1,
            set = "SetAbilityOption",
            get = "GetAbilityOption",
            args = {
                disabled = {
                    type = "toggle",
                    name = function () return format( L["Disable %s"], ( ability.item and ability.link or k ) ) end,
                    desc = function () return format( L["If checked, this ability will |cffff0000NEVER|r be recommended by the addon.  This can cause " ..
                        "issues for some specializations, if other abilities depend on you using %s."], ( ability.item and ability.link or k ) ) end,
                    width = 1.5,
                    order = 1,
                },

                boss = {
                    type = "toggle",
                    name = L["Boss Encounter Only"],
                    desc = format( L["If checked, the addon will not recommend %s unless you are in a boss fight (or encounter).  If left unchecked, %s can be recommended in any type of fight."], k, k ),
                    width = 1.5,
                    order = 1.1,
                },

                lineBreak1 = {
                    type = "description",
                    name = " ",
                    width = "full",
                    order = 1.9
                },

                toggle = RequireToggle( v, 1.2, toggles ),

                lineBreak5 = {
                    type = "description",
                    name = "",
                    width = "full",
                    order = 1.29,
                },

                -- Test Option for Separate Cooldowns
                noFeignedCooldown = {
                    type = "toggle",
                    name = L["|cFFFFD100(GLOBAL)|r When Cooldowns Shown Separately, Use Actual Cooldown"],
                    desc = L["If checked |cFFFFD100and|r Cooldowns are Shown Separately |cFFFFD100and|r Cooldowns are enabled, the addon will |cFFFF0000NOT|r pretend your " ..
                        "cooldown abilities are fully on cooldown.\n\nThis may help resolve scenarios where abilities become desynchronized due to behavior differences " ..
                        "between the Cooldowns display and your other displays.\n\n" ..
                        "See |cFFFFD100Toggles|r > |cFFFFD100Cooldowns|r for the |cFFFFD100Cooldown: Show Separately|r feature."],
                    set = function()
                        self.DB.profile.specs[ Status.specID ].noFeignedCooldown = not self.DB.profile.specs[ Status.specID ].noFeignedCooldown
                    end,
                    get = function()
                        return self.DB.profile.specs[ Status.specID ].noFeignedCooldown
                    end,
                    order = 1.3,
                    width = 3,
                },

                lineBreak4 = {
                    type = "description",
                    name = "",
                    width = "full",
                    order = 1.9,
                },

                targetMin = {
                    type = "range",
                    name = L["Minimum Targets"],
                    desc = format( L["If set above zero, the addon will only allow %s to be recommended, if there are at least this many detected enemies.  All other action list conditions must also be met.\nSet to zero to ignore."], k ),
                    width = 1.5,
                    min = 0,
                    max = 15,
                    step = 1,
                    order = 2,
                },

                targetMax = {
                    type = "range",
                    name = L["Maximum Targets"],
                    desc = format( L["If set above zero, the addon will only allow %s to be recommended if there are this many detected enemies (or fewer).  All other action list conditions must also be met.\nSet to zero to ignore."], k ),
                    width = 1.5,
                    min = 0,
                    max = 15,
                    step = 1,
                    order = 2.1,
                },

                lineBreak2 = {
                    type = "description",
                    name = "",
                    width = "full",
                    order = 2.11,
                },

                dotCap = {
                    type = "range",
                    name = L["Maximum Applications"],
                    desc = L["If set above zero, this ability will not be recommended when it has been applied to this number of targets (or more). If the aura is refreshable on your current target, this limit is ignored.\n\n" ..
                    "Set to zero to ignore this limit."],
                    width = 1.5,
                    min = 0,
                    max = 100,
                    step = 1,
                    order = 2.19,
                },

                clash = {
                    type = "range",
                    name = L["Clash"],
                    desc = format( L["If set above zero, the addon will pretend %s has come off cooldown this much sooner than it actually has.  " ..
                        "This can be helpful when an ability is very high priority and you want the addon to prefer it over abilities that are available sooner."], k ),
                    width = 1.5,
                    min = -1.5,
                    max = 1.5,
                    step = 0.05,
                    order = 2.2,
                },

                lineBreak3 = {
                    type = "description",
                    name = "",
                    width = "full",
                    order = 2.3,
                },

                keybind = {
                    type = "input",
                    name = L["Override Keybind Text"],
                    desc = function()
                        local output = L["If specified, the addon will show this text in place of the auto-detected keybind text when recommending this ability.  "
                            .. "This can be helpful if your keybinds are detected incorrectly or is found on multiple action bars."]

                        local detected = Rekili.KeybindInfo and Rekili.KeybindInfo[ ability.key ]
                        local found = false

                        if detected then
                            for page, text in pairs( detected.upper ) do
                                if not found then
                                    output = output .. "\n"
                                    found = true
                                end
                                output = format( L["%s\n|cFFFFD100%s|r detected on action page |cFFFFD100%d."], output, text, page )
                            end
                        end

                        if not found then
                            output = format( L["%s\n|cFFFFD100No keybind detected for this ability.|r"], output )
                        end

                        return output
                    end,
                    validate = function( info, val )
                        val = val:trim()
                        if val:len() > 6 then return L["Keybindings should be no longer than 6 characters in length."] end
                        return true
                    end,
                    width = 1.5,
                    order = 3,
                },

                noIcon = {
                    type = "input",
                    name = L["Icon Replacement"],
                    desc = L["If specified, the addon will attempt to load this texture instead of the default icon.  This can be a texture ID or a path to a texture file.\n\n" ..
                        "Leave blank and press Enter to reset to the default icon."],
                    icon = function()
                        local options = Rekili:GetActiveSpecOption( "abilities" )
                        return options and options[ v ] and options[ v ].icon or nil
                    end,
                    validate = function( info, val )
                        val = val:trim()
                        testFrame.Texture:SetTexture( "?" )
                        testFrame.Texture:SetTexture( val )
                        return testFrame.Texture:GetTexture() ~= "?"
                    end,
                    set = function( info, val )
                        val = val:trim()
                        if val:len() == 0 then val = nil end

                        local options = Rekili:GetActiveSpecOption( "abilities" )
                        options[ v ].icon = val
                    end,
                    hidden = function()
                        local options = Rekili:GetActiveSpecOption( "abilities" )
                        return ( options and rawget( options, v ) and options[ v ].icon )
                    end,
                    width = 1.5,
                    order = 3.1,
                },

                hasIcon = {
                    type = "input",
                    name = L["Icon Replacement"],
                    desc = L["If specified, the addon will attempt to load this texture instead of the default icon.  This can be a texture ID or a path to a texture file.\n\n" ..
                        "Leave blank and press Enter to reset to the default icon."],
                    icon = function()
                        local options = Rekili:GetActiveSpecOption( "abilities" )
                        return options and options[ v ] and options[ v ].icon or nil
                    end,
                    validate = function( info, val )
                        val = val:trim()
                        testFrame.Texture:SetTexture( "?" )
                        testFrame.Texture:SetTexture( val )
                        return testFrame.Texture:GetTexture() ~= "?"
                    end,
                    get = function()
                        local options = Rekili:GetActiveSpecOption( "abilities" )
                        return options and rawget( options, v ) and options[ v ].icon
                    end,
                    set = function( info, val )
                        val = val:trim()
                        if val:len() == 0 then val = nil end

                        local options = Rekili:GetActiveSpecOption( "abilities" )
                        options[ v ].icon = val
                    end,
                    hidden = function()
                        local options = Rekili:GetActiveSpecOption( "abilities" )
                        return not ( options and rawget( options, v ) and options[ v ].icon )
                    end,
                    width = 1.3,
                    order = 3.2,
                },

                showIcon = {
                    type = 'description',
                    name = "",
                    image = function()
                        local options = Rekili:GetActiveSpecOption( "abilities" )
                        return options and rawget( options, v ) and options[ v ].icon
                    end,
                    width = 0.2,
                    order = 3.3,
                }
            }
        }

        db.args.abilities.plugins.actions[ v ] = option
    end
end

-- A single refresh updates the open group in place and describes the item by its list label.
-- A full build uses the current link when available. The Disable control always reads the link live.
local function ItemOption( ability, key, label, toggles, refreshGroup )
    local option = refreshGroup or {}
    local itemText = not refreshGroup and ability.item and ability.link or label

    option.type = "group"
    option.name = function () return ability.name .. ( Registry.IsDisabled( key, true ) and "|cFFFF0000*|r" or "" ) end
    option.order = 1
    option.set = "SetItemOption"
    option.get = "GetItemOption"
    option.args = {
        disabled = {
            type = "toggle",
            name = function () return format( L["Disable %s"], ( ability.item and ability.link or label ) ) end,
            desc = function () return format( L["If checked, this ability will |cffff0000NEVER|r be recommended by the addon.  This can cause " ..
                "issues for some specializations, if other abilities depend on you using %s."], ( ability.item and ability.link or label ) ) end,
            width = 1.5,
            order = refreshGroup and 1 or 1.05,
        },

        boss = {
            type = "toggle",
            name = L["Boss Encounter Only"],
            desc = format( L["If checked, the addon will not recommend %s via [Use Items] unless you are in a boss fight (or encounter).  If left unchecked, %s can be recommended in any type of fight."], itemText, itemText ),
            width = 1.5,
            order = 1.1,
        },

        keybind = {
            type = "input",
            name = L["Override Keybind Text"],
            desc = L["If specified, the addon will show this text in place of the auto-detected keybind text when recommending this ability.  " ..
                "This can be helpful if the addon incorrectly detects your keybindings."],
            validate = function( info, val )
                val = val:trim()
                if val:len() > 6 then return L["Keybindings should be no longer than 6 characters in length."] end
                return true
            end,
            width = 1.5,
            order = 2,
        },

        toggle = RequireToggle( key, 3, toggles, true ),

        targetMin = {
            type = "range",
            name = L["Minimum Targets"],
            desc = format( L["If set above zero, the addon will only allow %s to be recommended via [Use Items] if there are at least this many detected enemies.\nSet to zero to ignore."], itemText ),
            width = 1.5,
            min = 0,
            max = 15,
            step = 1,
            order = 5,
        },

        targetMax = {
            type = "range",
            name = L["Maximum Targets"],
            desc = format( L["If set above zero, the addon will only allow %s to be recommended via [Use Items] if there are this many detected enemies (or fewer).\nSet to zero to ignore."], itemText ),
            width = 1.5,
            min = 0,
            max = 15,
            step = 1,
            order = 6,
        },

        clash = {
            type = "range",
            name = L["Clash"],
            desc = format( L["If set above zero, the addon will pretend %s has come off cooldown this much sooner than it actually has.  " ..
                "This can be helpful when an ability is very high priority and you want the addon to prefer it over abilities that are available sooner."], itemText ),
            width = 1.5,
            min = -1.5,
            max = 1.5,
            step = 0.05,
            order = 7,
        },
    }

    return option
end

function Rekili:EmbedItemOption( db, item )
    db = db or self.Options
    if not db then return end

    local ability = Registry.Abilities()[ item ]
    local label = Registry.ItemList()[ ability.item ] or ability.name
    local key = ability.itemKey or ability.key

    if not item or not ability.item or not label then
        Rekili:Error( "Unable to find %s / %s / %s in the itemlist.", item or "unknown", ability.item or "unknown", label or "unknown" )
        return
    end

    local equipment = db.args.items.plugins.equipment
    equipment[ key ] = ItemOption( ability, key, label, {}, equipment[ key ] or {} )
end


function Rekili:EmbedItemOptions( db )
    db = db or self.Options
    if not db then return end

    local abilities = {}
    local toggles = {}

    for k, v in pairs( Registry.Abilities() ) do
        if k == "potion" or v.item and not abilities[ v.itemKey or v.key ] then
            -- (TRK-3) an item's variant is its own entry, by its list label (its toggle named), not its item's
            local name = rawget( v, "variantOf" ) and Registry.AbilityList()[ v.key ] or Registry.ItemList()[ v.item ] or v.name
            if name then abilities[ name ] = v.itemKey or v.key end
        end
    end

    local equipment = db.args.items.plugins.equipment
    for label, key in orderedPairs( abilities ) do
        equipment[ key ] = ItemOption( Registry.Abilities()[ key ], key, label, toggles )
    end

    self.NewItemInfo = false
end
