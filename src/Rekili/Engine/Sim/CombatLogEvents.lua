-- Apply combat-log rows to cast history, target tracking and recent damage.
local addon, ns = ...
local Rekili = _G[ addon ]
local class, state = Rekili.Class, Rekili.State
local Facade = ns.Facade
local RegisterEvent, RegisterUnitEvent = ns.RegisterEvent, ns.RegisterUnitEvent
local CombatLogGetCurrentEventInfo, GetTime = Facade.CombatLogGetCurrentEventInfo, Facade.GetTime
local InCombatLockdown, IsInGroup, IsResting = Facade.InCombatLockdown, Facade.IsInGroup, Facade.IsResting
local UnitExists, UnitGUID = Facade.UnitExists, Facade.UnitGUID
local UnitInParty, UnitInRaid, UnitIsPlayer = Facade.UnitInParty, Facade.UnitInRaid, Facade.UnitIsPlayer
local TimerunningCheck = ns.TimerunningCheck

local cast_events = {
    SPELL_CAST_START        = true,
    SPELL_CAST_FAILED       = true,
    SPELL_CAST_SUCCESS      = true,
    SPELL_DAMAGE            = true,
    SPELL_AURA_REMOVED      = true,
    SPELL_EMPOWER_START     = true,
    SPELL_EMPOWER_INTERRUPT = true,
    SPELL_EMPOWER_END       = true
}


local aura_events = {
    SPELL_AURA_APPLIED      = true,
    SPELL_AURA_APPLIED_DOSE = true,
    SPELL_AURA_REFRESH      = true,
    SPELL_AURA_REMOVED      = true,
    SPELL_AURA_REMOVED_DOSE = true,
    SPELL_AURA_BROKEN       = true,
    SPELL_AURA_BROKEN_SPELL = true,
    SPELL_CAST_SUCCESS      = true -- it appears you can refresh stacking buffs w/o a SPELL_AURA_x event.
}


local dmg_events = {
    SPELL_DAMAGE            = true,
    SPELL_MISSED            = true,
    SPELL_PERIODIC_DAMAGE   = true,
    SPELL_PERIODIC_MISSED   = true,
    SWING_DAMAGE            = true,
    SWING_MISSED            = true,
    RANGE_DAMAGE            = true,
    RANGE_MISSED            = true,
    ENVIRONMENTAL_DAMAGE    = true,
    ENVIRONMENTAL_MISSED    = true
}


local direct_dmg_events = {
    SPELL_DAMAGE            = true,
    SPELL_MISSED            = true,
    SWING_DAMAGE            = true,
    SWING_MISSED            = true,
    RANGE_DAMAGE            = true,
    RANGE_MISSED            = true,
    ENVIRONMENTAL_DAMAGE    = true,
    ENVIRONMENTAL_MISSED    = true
}


local death_events = {
    UNIT_DIED               = true,
    UNIT_DESTROYED          = true,
    UNIT_DISSIPATES         = true,
    PARTY_KILL              = true,
    SPELL_INSTAKILL         = true,
}

local dmg_filtered = {
    [280705] = true, -- Laser Matrix.
    [450412] = true, -- Sentinel.
    [462952] = true, -- Squall Sailor's Citrine
}


local function IsActuallyFriend( unit )
    if not IsInGroup() then return false end
    if not UnitIsPlayer( unit ) then return false end
    if UnitInRaid( unit ) or UnitInParty( unit ) then return true end
    return false
end


local countDots = false
local countPets = false


function Rekili:UpdateDamageDetectionForCLEU()
    local settings = Rekili.Engine.settings
    local spec = rawget( settings.specs, state.spec.id )

    countDots = spec and spec.damageDots or false
    countPets = spec and spec.damagePets or false
end


-- Use dots/debuffs to count active targets.
-- Track dot power (until 6.0) for snapshotting.
-- Note that this was ported from an unreleased version of Rekili, and is currently only counting damaged enemies.
-- The avoids that refuse an ability outright (its cost given back), as the combat log names them.
local REFUSED = { DODGE = true, PARRY = true, MISS = true }

-- The pet's unit reads, once per moment (a row's time): a raid delivers many rows in one. The belief's summon model
-- moves UnitExists( "pet" ) with no event, so UNIT_PET alone can't hold them; it only drops them within a moment.
local petAt, petExists, petGUID

RegisterUnitEvent( "UNIT_PET", "player", nil, function()
    petAt = nil
end )

-- These positional fields have different meanings in each combat-log layout.
-- The same handler sees direct damage and fully absorbed hits.
local function incomingDamage( time, subtype, spellID, spellName, school, amount, interrupt, absorbed )
    local damage, damageType
    if subtype == "ENVIRONMENTAL_DAMAGE" then
        damage, damageType = spellName, 1
    elseif subtype == "ENVIRONMENTAL_MISSED" then
        if spellName == "ABSORB" then damage, damageType = amount, 1 end
    elseif subtype == "SWING_DAMAGE" then
        damage, damageType = spellID, 1
    elseif subtype == "SWING_MISSED" then
        if spellID == "ABSORB" then damage, damageType = interrupt, 1 end
    elseif subtype:find( "_MISSED" ) then
        if amount == "ABSORB" then damage, damageType = absorbed, school or 1 end
    else
        damage, damageType = amount, school
    end

    if damage and damage > 0 then
        ns.storeDamage( time, damage, bit.band( damageType, 0x1 ) == 1 )
    end
end

local function trackAura( subtype, spellID, destGUID, time, amSource, friendly, countTarget )
    if subtype == "SPELL_AURA_APPLIED" or subtype == "SPELL_AURA_REFRESH" or subtype == "SPELL_AURA_APPLIED_DOSE" then
        ns.trackDebuff( spellID, destGUID, time, true )
        if countTarget then ns.updateTarget( destGUID, time, amSource, spellID ) end
    elseif subtype == "SPELL_PERIODIC_MISSED" or subtype == ( friendly and "SPELL_PERIODIC_HEAL" or "SPELL_PERIODIC_DAMAGE" ) then
        ns.trackDebuff( spellID, destGUID, time )
        if countTarget then ns.updateTarget( destGUID, time, amSource ) end
    elseif ( destGUID and subtype == "SPELL_AURA_REMOVED" ) or subtype == "SPELL_AURA_BROKEN" or subtype == "SPELL_AURA_BROKEN_SPELL" then
        ns.trackDebuff( spellID, destGUID )
    end
end

local function CLEU_HANDLER( event, timestamp, subtype, hideCaster, sourceGUID, sourceName, sourceFlags, sourceRaidFlags, destGUID, destName, destFlags, destRaidFlags, spellID, spellName, school, amount, interrupt, a, b, c, d, offhand, multistrike, ... )
    -- This is used by both RegisterCombatLogEvent( x ) and RegisterHook( "COMBAT_LOG_EVENT_UNFILTERED", x ).
    ns.callHook( "COMBAT_LOG_EVENT_UNFILTERED", timestamp, subtype, hideCaster, sourceGUID, sourceName, sourceFlags, sourceRaidFlags, destGUID, destName, destFlags, destRaidFlags, spellID, spellName, school, amount, interrupt, a, b, c, d, offhand, multistrike, ... )

    if death_events[ subtype ] then
        if ns.isTarget( destGUID ) then
            ns.eliminateUnit( destGUID, true )

        elseif ns.isMinion( destGUID ) then
            local npcid = destGUID:match("(%d+)-%x-$")
            npcid = npcid and tonumber( npcid )

            if npcid == state.pet.guardian_of_azeroth.id then
                state.pet.guardian_of_azeroth.summonTime = 0
            end

            ns.updateMinion( destGUID )
        end
        return
    end

    local time = GetTime()

    if time ~= petAt then petAt, petExists, petGUID = time, UnitExists( "pet" ), UnitGUID( "pet" ) end

    local amSource  = ( sourceGUID == state.GUID )
    local petSource = ( petExists and sourceGUID == petGUID )
    local amTarget  = ( destGUID   == state.GUID )
    local isSensePower = ( class.auras.sense_power_active and spellID == 361022 )

    -- Check for Timerunning aura (1238465) on player
    if ( amTarget or amSource ) and spellID == 1238465 and aura_events[ subtype ] then
        TimerunningCheck()
    end

    if not InCombatLockdown() and not ( amSource or petSource or amTarget ) then return end

    if subtype == 'SPELL_SUMMON' and amSource then
        -- Guardian of Azeroth check.
        -- ID is 152396.
        local npcid = destGUID:match("(%d+)-%x-$")
        npcid = npcid and tonumber( npcid )

        if npcid == state.pet.guardian_of_azeroth.id then
            state.pet.guardian_of_azeroth.summonTime = time
        end

        ns.updateMinion( destGUID, time )
        return
    end

    if dmg_events[ subtype ] and not ( amSource or petSource ) and amTarget then
        incomingDamage( time, subtype, spellID, spellName, school, amount, interrupt, a )
    end

    local minion = ns.isSummoned( sourceGUID ) or sourceGUID == petGUID

    if not ( amSource or petSource or isSensePower ) and not ( state.role.tank and destGUID == state.GUID ) and ( not minion or not countPets ) then
        return
    end

    local hostile = ( bit.band( destFlags, COMBATLOG_OBJECT_REACTION_FRIENDLY ) == 0 ) and not IsActuallyFriend( destName )

    if amSource then
        -- Forever (border batch 2, E14): our ability refused outright (dodged, parried, missed: its cost comes back)
        -- is a reason for a sooner cycle.
        if subtype == "SPELL_MISSED" and REFUSED[ amount ] and class.abilities[ spellID ] then
            Rekili:ForceUpdate( subtype )
        end

        -- A direct ticket carries the successful cast's timestamp, even when its row
        -- arrives after a second bolt has launched.
        if subtype == "SPELL_DAMAGE" or subtype == "SPELL_MISSED" then
            local spell = class.abilities[ spellID ]
            if spell and spell.impactStack then
                for _, e in ipairs( state.realQueue ) do
                    if e.type == "PROJECTILE_IMPACT" and e.action == spell.key and e.start == timestamp then
                        state:RemoveEvent( e, true )
                        Rekili:ForceUpdate( "PROJECTILE_IMPACT" )
                        break
                    end
                end
            end
        end

        if cast_events[ subtype ] then
            local ability = class.abilities[ spellID ]

            if ability then
                destGUID = ns.HandlePlayerCast( subtype, ability, destGUID, ability.impactStack and timestamp or time, amount )
            end

            state.gcd.lastStart = max( state.gcd.lastStart, Facade.C_Spell.GetSpellCooldown( ns.GCD_SPELL ).startTime )
        end
    end

    if state.role.tank and state.GUID == destGUID and subtype:sub(1,5) == 'SWING' and not IsActuallyFriend( sourceName ) then
        -- Forever (L1691 item 1): no known attacker is no enemy. Tested here, not above: the next branch is our own swing's.
        if sourceGUID ~= "" then ns.updateTarget( sourceGUID, time, true ) end

    elseif subtype:sub( 1, 5 ) == 'SWING' and not multistrike then
        -- Forever (border batch 2, E14): our landed swing (its resource) is a reason for a sooner cycle; the swing
        -- timer's unpaid close is SWING_DAMAGE 0 (amount rides the spellID slot) and is not one.
        if amSource and subtype == 'SWING_DAMAGE' and type( spellID ) == 'number' and spellID > 0 then Rekili:ForceUpdate( subtype ) end

    -- Player/Minion Event
    elseif ( amSource or petSource or isSensePower ) or ( countPets and minion ) or ( sourceGUID == destGUID and sourceGUID == UnitGUID( 'target' ) ) then
        local aura = class.auras and class.auras[ spellID ]

        if aura then
            if hostile and sourceGUID ~= destGUID and not aura.friendly then
                trackAura( subtype, spellID, destGUID, time, amSource, false, countDots and ( not minion or countPets ) )
            elseif ( amSource or petSource or isSensePower ) and aura.friendly then
                trackAura( subtype, spellID, destGUID, time, amSource, true, false )
            end
        end

        if hostile and ( countDots and dmg_events[ subtype ] or direct_dmg_events[ subtype ] ) and not dmg_filtered[ spellID ] then
            -- Don't wipe overkill targets in rested areas (it is likely a dummy).
            -- Interrupt is actually overkill.
            if not IsResting() and ( ( ( subtype == "SPELL_DAMAGE" or subtype == "SPELL_PERIODIC_DAMAGE" ) and interrupt > 0 ) or ( subtype == "SWING_DAMAGE" and spellName > 0 ) ) and ns.isTarget( destGUID ) then
                ns.eliminateUnit( destGUID, true )
            elseif not ( subtype == "SPELL_MISSED" and amount == "IMMUNE" ) then
                ns.updateTarget( destGUID, time, amSource, spellID )
            end
        end
    end
end
Rekili:ProfileCPU( "CLEU_HANDLER", CLEU_HANDLER )
RegisterEvent( "COMBAT_LOG_EVENT_UNFILTERED", function ( event ) CLEU_HANDLER( event, CombatLogGetCurrentEventInfo() ) end )


do
    local function UNIT_COMBAT( event, unit, action, _, amount )
        if amount and amount > 0 and action == 'HEAL' then
            ns.storeHealing( GetTime(), amount )
        end
    end
    Rekili:ProfileCPU( "UNIT_COMBAT", UNIT_COMBAT )
    RegisterUnitEvent( "UNIT_COMBAT", "player", nil, UNIT_COMBAT )
end
