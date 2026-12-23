-- Equipped items, set bonuses, weapon selectors and the talent refresh that follows a gear scan.
local addon, ns = ...
local Rekili = _G[ addon ]
local class, state = Rekili.Class, Rekili.State
local Facade = ns.Facade
local RegisterEvent = ns.RegisterEvent
local C_Item = Facade.C_Item
local GetInventoryItemID, GetTalentInfoByID = Facade.GetInventoryItemID, Facade.GetTalentInfoByID
local IsPlayerSpell, SpellIsSelfBuff = Facade.IsPlayerSpell, Facade.SpellIsSelfBuff
local UnitAttackSpeed = Facade.UnitAttackSpeed
local insert, sort, wipe = table.insert, table.sort, table.wipe
local formatKey = ns.formatKey
local FindStringInInventoryItemTooltip = ns.FindStringInInventoryItemTooltip
local ResetDisabledGearAndSpells = ns.ResetDisabledGearAndSpells

local CGetItemInfo = C_Item.GetItemInfo
local GetItemInfoInstant = C_Item.GetItemInfoInstant

-- The gear scan's weapon kind (ranged.bow ...): the client's weapon subclass -> kind, read by enum name so a client
-- without one answers no kind instead of raising at load.
local WEAPON_CLASS = Enum.ItemClass and Enum.ItemClass.Weapon
local WEAPON_KIND = {}
do
    local sub = Enum.ItemWeaponSubclass or {}
    for name, kind in pairs( {
        Axe1H = "axe", Axe2H = "axe", Mace1H = "mace", Mace2H = "mace", Sword1H = "sword", Sword2H = "sword",
        Dagger = "dagger", Unarmed = "fist", Staff = "staff", Polearm = "polearm",
        Bows = "bow", Guns = "gun", Crossbow = "crossbow", Thrown = "thrown", Wand = "wand",
    } ) do
        if sub[ name ] then WEAPON_KIND[ sub[ name ] ] = kind end
    end
end
local HAND_OF_SLOT = { [ 16 ] = "weapon", [ 17 ] = "off_hand", [ 18 ] = "ranged" } -- state.weapon is the main hand
local IsEquippedItem = C_Item.IsEquippedItem
local GetDetailedItemLevelInfo = C_Item.GetDetailedItemLevelInfo
local UA_GetPlayerAuraBySpellID = Facade.C_UnitAuras.GetPlayerAuraBySpellID
local IsUsableItem = C_Item.IsUsableItem
local GetItemSpell = C_Item.GetItemSpell

function ns.updateTalents()
    for k, _ in pairs( state.talent ) do
        state.talent[ k ].enabled = false
    end

    for k, v in pairs( class.talents ) do
        local _, name, _, enabled, _, sID, _, _, _, _, known, rank = GetTalentInfoByID( v, 1 )

        if not name then
            -- We probably used a spellID.
            enabled = IsPlayerSpell( v )
        end

        enabled = enabled or known

        -- Forever: the facade answers a 12th return, the rank (event-facade decision 7); upstream's shape has none.
        rank = rank or 0
        if rawget( state.talent, k ) then
            state.talent[ k ].enabled = enabled
            state.talent[ k ].rank = rank
        else
            state.talent[ k ] = { enabled = enabled, rank = rank }
        end
    end

    ResetDisabledGearAndSpells()
end

do
    local function itemSorter( a, b )
        local action1, action2 = class.abilities[ a.action ].cooldown, class.abilities[ b.action ].cooldown
        return action1 > action2
    end

    -- (TRK-3, L2193) an item whose own toggle has a list (Rekili.lua itemPack: the Defensives toggle's) never joins
    -- `use_items`: it waits there for the verb on that toggle, whose pack line carries the health threshold (Core.lua)
    local function buildUseItemsList()
        local lists = class.itemPack.lists
        for _, list in pairs( lists ) do wipe( list ) end

        if #state.items > 0 then
            for i, item in ipairs( state.items ) do
                if not Rekili:IsItemScripted( item ) then
                    local ability = class.abilities[ item ]
                    insert( ability and lists[ ability.toggle ] or lists.items, {
                        action = item,
                        enabled = true,
                        criteria = "( ! settings.boss || boss ) & " ..
                            "( settings.targetMin = 0 || active_enemies >= settings.targetMin ) & " ..
                            "( settings.targetMax = 0 || active_enemies <= settings.targetMax )"
                    } )
                end
            end
        end

        for _, list in pairs( lists ) do sort( list, itemSorter ) end

        Rekili:LoadItemScripts()
    end

    function Rekili:UpdateUseItems()
        if not Rekili.PLAYER_ENTERING_WORLD then
            C_Timer.After( 1, buildUseItemsList )
            return
        end

        buildUseItemsList()
    end


    local GearHooks = {}

    -- A simple way to keep special gear handling in its own system.
    function Rekili:RegisterGearHook( r, u )
        insert( GearHooks, {
            reset = r,
            update = u
        } )
    end

    local maxItemSlot = Enum.ItemSlotFilterTypeMeta.MaxValue

    local timer

    local function Update()
        ns.updateGear()
    end

    local function QueueUpdate()
        if timer and not timer:IsCancelled() then timer:Cancel() end
        timer = C_Timer.NewTimer( 1, Update )
    end
    ns.queueGearUpdate = QueueUpdate -- SpecializationChanged's re-read 1 s after a rebuild (gear-aware spec Q2)

    local function resetSlot( slot )
        slot.__id, slot.ilvl = 0, 0
        slot.__ability, slot.__usable = "null_cooldown", false
        slot.__has_use_buff, slot.__has_use_damage = false, false
        slot.__use_buff_duration, slot.__proc = 0.01, false
    end

    local nonBuff = { damage = true, healing = true, mana = true, absorb = true, speed = true }

    local function readUseBuff( slot, ability, spellID, filterDeclared )
        local aura = class.auras[ ability.self_buff or spellID ]
        if spellID and SpellIsSelfBuff( spellID ) and aura then
            slot.__has_use_buff = not aura.ignore_buff and not nonBuff[ ability.proc ]
        elseif ability.self_buff then
            -- Only the first trinket historically filters a declared buff when the client reports none.
            slot.__has_use_buff = not filterDeclared or ( not aura.ignore_buff and not nonBuff[ ability.proc ] )
        else
            return
        end
        slot.__use_buff_duration = aura and aura.duration > 0 and aura.duration or 0.01
    end

    local function scanTrinket( index, slot, alias, fallback )
        local item = GetInventoryItemID( "player", index )
        resetSlot( slot )
        if not item then return end

        slot.__id, slot.ilvl = item, GetDetailedItemLevelInfo( item )
        local usable = IsUsableItem( item )
        local _, spellID = GetItemSpell( item )
        local key = class.itemMap[ item ]
        local ability = fallback
        if key then
            ability = class.abilities[ key ]
            if not ability then error( "Missing ability for equipped item " .. item .. ": " .. key ) end
        end
        class.abilities[ alias ] = ability
        class.specs[ 0 ].abilities[ alias ] = ability

        if key then
            slot.__usable, slot.__ability = usable, key
            slot.__has_use_damage = ability.proc == "damage"
            readUseBuff( slot, ability, spellID, index == 13 )
        end

        if key and usable then
            state.cooldown[ alias ] = state.cooldown[ ability.key ]
            slot.cooldown = state.cooldown[ alias ]
        else
            slot.cooldown = state.cooldown.null_cooldown
        end

        -- In combat the tooltip lines are secret, so this read answers false.
        if not usable then slot.__proc = FindStringInInventoryItemTooltip( "^" .. ITEM_SPELL_TRIGGER_ONEQUIP, index, true, true ) end
    end

    -- The scan itself (ns.updateGear below runs it).
    local function scanGear()
        wipe( state.set_bonus )

        for _, hook in ipairs( GearHooks ) do
            if hook.reset then hook.reset() end
        end

        wipe( state.items )

        for set, items in pairs( class.gear ) do
            state.set_bonus[ set ] = 0
            for item, _ in pairs( items ) do
                if item > maxItemSlot and IsEquippedItem( item ) then
                    state.set_bonus[ set ] = state.set_bonus[ set ] + 1
                end
            end
        end

        for bonus, aura in pairs( class.setBonuses ) do
            if UA_GetPlayerAuraBySpellID( aura ) then
                state.set_bonus[ bonus ] = 1
            end
        end

        scanTrinket( 13, state.trinket.t1, "trinket1", class.abilities.actual_trinket1 )
        scanTrinket( 14, state.trinket.t2, "trinket2", class.abilities.actual_trinket2 )

        state.main_hand.size = 0
        state.off_hand.size = 0
        state.weapon.kind, state.off_hand.kind, state.ranged.kind = nil, nil, nil

        local MH = GetInventoryItemID( "player", 16 )

        resetSlot( state.trinket.main_hand )
        class.abilities.main_hand = class.abilities.actual_main_hand

        if MH then
            local isUsable = IsUsableItem( MH )
            local _, spellID = GetItemSpell( MH )
            local tSpell = class.itemMap[ MH ]
            local ability = class.abilities[ tSpell ]

            if ability and tSpell then
                class.abilities.main_hand = class.abilities[ tSpell ]
                class.specs[ 0 ].abilities.main_hand = class.abilities[ tSpell ]

                readUseBuff( state.trinket.main_hand, ability, spellID, false )
                if not isUsable then
                    state.trinket.main_hand.cooldown = state.cooldown.null_cooldown
                else
                    state.cooldown.main_hand = state.cooldown[ ability.key ]
                    state.trinket.main_hand.cooldown = state.cooldown.main_hand
                end
            else
                class.abilities.main_hand = class.abilities.actual_main_hand
                class.specs[ 0 ].abilities.main_hand = class.abilities.actual_main_hand
                state.trinket.main_hand.cooldown = state.cooldown.null_cooldown
            end

            if not isUsable then state.trinket.t2.__proc = FindStringInInventoryItemTooltip( "^" .. ITEM_SPELL_TRIGGER_ONEQUIP, 16, true, true ) end
        end

        for i = 1, 19 do
            local item = GetInventoryItemID( "player", i )

            if item then
                state.set_bonus[ item ] = 1
                local key, _, _, _, _, _, _, _, equipLoc = CGetItemInfo( item )
                if key then
                    key = formatKey( key )
                    state.set_bonus[ key ] = 1
                end

                local classID, subClassID
                if i >= 16 and i <= 18 then
                    -- the client's item data needs no item cache: the size and kind of an item not cached yet
                    local _, _, _, loc
                    _, _, _, loc, _, classID, subClassID = GetItemInfoInstant( item )
                    equipLoc = equipLoc or loc
                end

                if i == 16 then
                    if equipLoc == "INVTYPE_2HWEAPON" then
                        state.main_hand.size = 2
                    elseif equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND" then
                        state.main_hand.size = 1
                    elseif equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT" then
                        state.set_bonus.ranged = 1
                    end
                elseif i == 17 then
                    if equipLoc == "INVTYPE_2HWEAPON" then
                        state.off_hand.size = 2
                    elseif equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND" then
                        state.off_hand.size = 1
                    elseif equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT" then
                        state.set_bonus.ranged = 1
                    elseif equipLoc == "INVTYPE_SHIELD" then
                        state.set_bonus.shield = 1
                    end
                end

                if classID and classID == WEAPON_CLASS then -- a relic, shield or held-in-off-hand item has no kind
                    state[ HAND_OF_SLOT[ i ] ].kind = WEAPON_KIND[ subClassID ]
                end


                -- Fire any/all GearHooks.
                for _, hook in ipairs( GearHooks ) do
                    if hook.update then hook.update( i, item ) end
                end

                local usable = class.itemMap[ item ]
                if usable then insert( state.items, usable ) end
            end
        end

        ns.updateTalents()

        Rekili:UpdateUseItems()
        state.swings.mh_speed, state.swings.oh_speed = UnitAttackSpeed( "player" )
    end

    function ns.updateGear()
        if not Rekili.PLAYER_ENTERING_WORLD then
            QueueUpdate()
            return
        end
        local ok, err = pcall( scanGear )
        -- the selectors' weapon.size (Spec/Activation.lua: a change re-picks), handed over even when a step of the scan
        -- raised, so the login hold always releases (L2128 review M1); the error still surfaces, after it
        ns.HandSizeRead( state.weapon.size )
        if not ok then error( err, 0 ) end
    end

    RegisterEvent( "PLAYER_EQUIPMENT_CHANGED", QueueUpdate )
end


do
    local timer

    local function Update()
        ns.updateTalents()
    end

    local function QueueUpdate()
        if timer and not timer:IsCancelled() then timer:Cancel() end
        timer = C_Timer.NewTimer( 0.5, Update )
    end

    local talentEvents = {
        "TRAIT_CONFIG_CREATED",
        "ACTIVE_COMBAT_CONFIG_CHANGED",
        "STARTER_BUILD_ACTIVATION_FAILED",
        "TRAIT_CONFIG_DELETED",
        "TRAIT_CONFIG_UPDATED",
        "CONFIG_COMMIT_FAILED",
        "PLAYER_ALIVE",
        "PLAYER_UNGHOST"
    }

    for _, event in pairs( talentEvents ) do
        RegisterEvent( event, QueueUpdate )
    end
end
