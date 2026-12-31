local _, addon = ...
local Rekili = _G.Rekili
if not Rekili or not Rekili.IsForever or not Rekili.IsForever() then
    return
end

local client = Rekili.Client
local _, class = client.UnitClass("player")
if class ~= "MAGE" then
    return
end

local SHARE_FORMAT = "Rekili:1"
local DEFAULT_VERSION = 20261231001
local registered = false

local function mutePackBanners()
    local notify = Rekili.Notify
    local packNames = {}
    for _, pack in ipairs(addon.packs) do
        packNames[pack.name] = true
    end

    function Rekili:Notify(message, duration)
        -- Rekili highlights priority names in its six-second update and talent-selection banners.
        if duration == 6 and type(message) == "string" then
            local hasJasnahPack = false
            for name in message:gmatch("|cFFFFD100(.-)|r") do
                if not packNames[name] then
                    return notify(self, message, duration)
                end
                hasJasnahPack = true
            end
            if hasJasnahPack then
                return
            end
        end
        return notify(self, message, duration)
    end
end

-- Compare allocated ranks in Forever tree order, independent of client language.
-- Equal totals make the sum of shared points equivalent to the smallest rank distance.
local trees = {
    {
        "wand_specialization",
        "improved_channeling",
        "arcane_resilience",
        "arcane_subtlety",
        "magic_absorption",
        "arcane_concentration",
        "missile_barrage",
        "arcane_geometry",
        "arcane_impact",
        "arcane_blast",
        "arcane_shielding",
        "improved_counterspell",
        "arcane_meditation",
        "arcane_wrath",
        "presence_of_mind",
        "arcane_mind",
        "arcane_instability",
        "arcane_power",
    },
    {
        "incineration",
        "improved_fireball",
        "ignite",
        "flame_throwing",
        "impact_talent",
        "burning_soul",
        "improved_flamestrike",
        "pyroblast",
        "wake_of_fire",
        "improved_scorch",
        "improved_fire_ward",
        "heating_up",
        "master_of_elements",
        "critical_mass",
        "blast_wave",
        "fire_power",
        "combustion",
    },
    {
        "frost_warding",
        "improved_frostbolt",
        "elemental_precision",
        "ice_shards",
        "frostbite",
        "improved_frost_nova",
        "permafrost",
        "frost_channeling",
        "improved_blizzard",
        "ice_lance",
        "arctic_reach",
        "ice_block",
        "shatter",
        "improved_cone_of_cold",
        "cold_snap",
        "fingers_of_frost",
        "winters_chill_talent",
        "ice_barrier",
    },
}
local function registerClosest(kit)
    local builds, noChill, arcane, arcaneFire = {}, nil
    local function points(build)
        local ranks, tree = {}, 0
        for digits in (build .. "-"):gmatch("(%d*)%-") do
            tree = tree + 1
            for pos = 1, #digits do
                local n = tonumber(digits:sub(pos, pos))
                if n > 0 then
                    ranks[trees[tree][pos]] = n
                end
            end
        end
        return ranks
    end
    for _, pack in ipairs(addon.packs) do
        if pack.build then
            local row = { pack = pack, points = points(pack.build) }
            if pack.id == "jasnah-mage-frost-9-5-37" then
                -- Frontier also recognizes the 12/3/36 Incineration variant.
                row.alternate = points("203205-3-053500031121331251")
            elseif pack.name == addon.arcaneFireName then
                arcaneFire = pack
            elseif pack.spec == "arcane" then
                arcane = pack
            end
            builds[#builds + 1] = row
        elseif pack.id == "jasnah-mage-frost-no-wc" then
            noChill = pack
        end
    end
    function addon.SpellBuild()
        if client.IsPlayerSpell(client.KnownSpellID(1326079) or 1326079) then
            return client.IsPlayerSpell(client.KnownSpellID(11366) or 11366) and arcaneFire or arcane
        end
    end
    local function nearest(ranks, a, b, c)
        local frontier = addon.Character().frontier
        if frontier and a + b + c == 0 then
            return addon.SpellBuild()
        end
        if c > a and c > b and ranks.ice_barrier.rank > 0 and ranks.winters_chill_talent.rank == 0 then
            return noChill
        end
        local best, score = nil, 0
        for _, row in ipairs(builds) do
            local same = 0
            for k, n in pairs(frontier and row.alternate or row.points) do
                same = same + math.min(n, ranks[k].rank)
            end
            -- In Frontier the two Frost templates come last, in reverse order.
            if same > score or frontier and same == score and best and best.spec == "frost" then
                best, score = row.pack, same
            end
        end
        if best and best.spec == "frost" and ranks.winters_chill_talent.rank == 0 then
            return noChill
        end
        return best
    end
    -- The core checks manual selections first. These selectors only run at
    -- specialization changes, never during the recommendation loop.
    for i, pack in ipairs(addon.packs) do
        if pack.build or pack == noChill then
            local target = { spec = pack.spec, pack = pack.name }
            kit:RegisterSelector("jasnah_closest_" .. i, target, function(a, b, c)
                -- Selectors.lua supplies the talent cursor.
                -- luacheck: read globals talent
                return addon.Character().nearest == true and nearest(talent, a, b, c) == pack
            end)
            table.insert(kit.selectors, 1, table.remove(kit.selectors))
        end
    end
end

-- A range check belongs to the spell's learned rank. Absence of a reading
-- is different from the client positively reporting an unreachable target.
function Rekili:JasnahSpellInRange(key, spellID)
    local ability = self.Class.abilities[key]
    if not ability then
        return
    end
    if
        key == "ice_barrier"
        or key == "evocation"
        or key == "cold_snap"
        or key == "combustion"
        or key == "presence_of_mind"
        or key == "arcane_power"
    then
        return true
    end
    local hostile = client.UnitCanAttack("player", "target")
    if client.issecretvalue(hostile) or not hostile then
        return
    end
    if key == "cone_of_cold" then
        local low, high = client.LibRangeCheck:GetRange("target")
        if high and high <= 10 then
            return true
        elseif low and low >= 10 then
            return false
        end
        return
    end
    local inRange = client.C_Spell.IsSpellInRange(ability.rangeSpell or spellID or ability.id, "target")
    return inRange
end

local function registerPacks()
    if registered then
        return true
    end

    local kit = Rekili.Class and Rekili.Class.kit
    if not kit or kit.token ~= "MAGE" then
        return false
    end
    local contentAPI = client.C_AddOns.GetAddOnMetadata("Rekili_Mage", "X-Rekili-ContentAPI")
    if contentAPI ~= "16" and contentAPI ~= "18" then
        return false
    end

    local serializer = LibStub:GetLibrary("AceSerializer-3.0")
    local deflate = LibStub:GetLibrary("LibDeflate")
    local packIDs = {}

    -- Well of Sorrow puts the free-cast debuff on individual players.
    kit:RegisterAura("power_overwhelming", { id = 1293537, shared = "player", dot = "debuff" })
    kit:RegisterCostMod({ aura = "power_overwhelming", playerDebuff = true, pct = -1 })
    addon.RegisterConsumables(Rekili, kit)
    if addon.RegisterTargets then
        addon.RegisterTargets(Rekili, kit)
    end
    if addon.RegisterStrategy then
        addon.RegisterStrategy(Rekili, kit)
    end
    local windows = { arcane_wrath = 0.15, fire_blast = 0.15 }
    kit:RegisterHook("priorityWindow", function(default, name)
        return addon.ByName[name] and addon.Options().frontier and windows or default
    end, true)
    kit:RegisterHook("reset_precast", function()
        local state = Rekili.State
        if
            state.rangefilter
            and (state.display == "Primary" or state.display == "AOE")
            and addon.Options().frontier
        then
            -- Distance is a cue to move. Fire Blast has its own reach check
            -- in the priority, even with the display range filter disabled.
            state.rangefilter = false
        end
    end, true)
    -- Read the projected aura at each slot's start. A stack expiring during
    -- this cast won't carry into the next one. Keep explicit APL labels.
    local numbers = { "1", "2", "3", "4" }
    kit:RegisterHook("recommendation", function(slot, name)
        if not addon.ByName[name] then
            return
        end
        local display = Rekili.State.display
        if (display == "Primary" or display == "AOE") and addon.Options().frontier then
            slot.exactQueue = true
            slot.outOfRange = Rekili:JasnahSpellInRange(slot.actionName) == false
            slot.noRepeat = windows[slot.actionName] ~= nil
        end
        if slot.actionName == "arcane_blast" and not slot.label and addon.Character().display.blastNumber then
            local aura = Rekili.State.buff.arcane_blast
            slot.label = numbers[aura.remains > slot.castTime and math.min(4, aura.stack + 1) or 1]
        end
    end, true)

    for index, pack in ipairs(addon.packs) do
        addon.ByName[pack.name] = pack
        local version = pack.version or DEFAULT_VERSION
        local serialized = serializer:Serialize({
            format = SHARE_FORMAT,
            type = "package",
            name = pack.name,
            date = version,
            payload = {
                author = "Jasnah Mage",
                desc = pack.description,
                spec = "MAGE:" .. pack.spec,
                lists = pack.lists,
            },
        })
        local compressed = deflate:CompressDeflate(serialized, { level = 5 })
        local import = SHARE_FORMAT .. ":" .. deflate:EncodeForPrint(compressed)
        kit:RegisterPack(pack.name, version, import)
        packIDs[pack.name] = pack.id
        if pack.matches then
            kit:RegisterSelector("jasnah_mage_" .. index, { spec = pack.spec, pack = pack.name }, pack.matches)
            -- More specific talent matches precede their broader class selectors.
            if pack.first or pack.name == addon.arcaneFireName then
                table.insert(kit.selectors, 1, table.remove(kit.selectors))
            end
        end
    end
    registerClosest(kit)
    if kit.RegisterPackIDs then
        kit:RegisterPackIDs(packIDs)
    end
    local recordStop = addon.EnableFightReview(Rekili, addon.arcaneFireName)
    addon.EnableMissileCue(Rekili, addon.arcaneFireName, recordStop)
    mutePackBanners()
    registered = true
    return true
end

-- Rekili loads Rekili_Mage on demand during its initialization.
if not registerPacks() then
    local frame = client.CreateFrame("Frame")
    frame:RegisterEvent("ADDON_LOADED")
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:SetScript("OnEvent", function(self, event, name)
        if event == "ADDON_LOADED" and name ~= "Rekili_Mage" then
            return
        end
        if registerPacks() or event == "PLAYER_LOGIN" then
            self:UnregisterAllEvents()
        end
        if not registered and event == "PLAYER_LOGIN" then
            print("|cff33ccffJasnah Mage|r: Rekili and its Mage module (content API 16 or 18) are required.")
        end
    end)
end
