-- Rekili_Shared/Shared/Consumables.lua
-- The consumables every class shares on Forever (shared-content spec §4.3), through Engine/Schema/Shared.lua into `all`: the
-- `potion` action and auras core reads by name, the Healthstone from Forever's items (DB2 1.60.1.70338: the five
-- ranks and their Improved Healthstone variants), the healing potions (L1808), the mana and energy consumables as their
-- own actions, and the on-use items that restore mana. No potion is registered for the `potion` verb, nor flask or
-- food: the default priorities leave them out.
-- Healing item casts start cooldowns only. The client supplies player health,
-- including actual heals. The generic potion verb has no use-spell alias.

local C_Item = Rekili.Client.C_Item
local GetItemCount = C_Item.GetItemCount
local issecretvalue = Rekili.Client.issecretvalue

-- Whether the client says an item is usable now; a secret answer is not usable (as Items.lua reads it).
local function IsUsableItem(item)
    local ok = C_Item.IsUsableItem(item)
    return not issecretvalue(ok) and ok == true
end
local L = Rekili:GetLocale("Rekili_Shared")

-- An item's name as the player's client shows it (architecture section 9: names the client translates come from
-- the client): its item data, plain (W PR13), read once here; `fallback` (the shared content's string) while the
-- client has not cached the item. One plain item stands for every rank: 5509 is "Healthstone", 929 "Healing
-- Potion" (the wowsims pin's db.json).
local function itemName(id, fallback)
    local name = C_Item.GetItemInfo(id)
    if type(name) == "string" and name ~= "" then
        return name
    end
    return fallback
end

local class = Rekili.Class
local state = Rekili.State -- upvalue: Rekili setfenv's ability functions to `state`, where the name `state` is not a key
-- Hybrid classes can switch roles without reloading the shared pack.
local file = class.file
local usesTea = file == "ROGUE" or file == "DRUID"
local usesMana = file ~= "WARRIOR" and file ~= "ROGUE"
local caster = usesMana and file ~= "HUNTER"
local physical = file ~= "MAGE" and file ~= "PRIEST" and file ~= "WARLOCK"
local tank = file == "DRUID" or file == "PALADIN" or file == "WARRIOR"
-- Class eligibility, action, item, use spell, buff duration and (where applicable) creature type.
local potions = {
    { caster, "major_spellblasting_potion", 250937, 1251932, 30 },
    { caster, "potion_of_elemental_purging", 250954, 1252558, 300, "elemental" },
    { physical, "major_frenzy_potion", 250943, 1251940, 30 },
    { physical, "potion_of_beast_slaying", 250955, 1252559, 300, "beast" },
    { physical, "potion_of_demon_slaying", 9224, 11406, 300, "demon" },
    { file == "WARRIOR", "mighty_rage_potion", 13442, 17528, 20 },
    { tank, "greater_stoneshield_potion", 13455, 17540, 120 },
}
local aliases, potionGroup = { "fake_potion" }, { "healing_potion", "major_mana_potion" }
if usesMana then
    potionGroup[#potionGroup + 1] = "mana_potion"
end
for _, row in ipairs(potions) do
    if row[1] then
        aliases[#aliases + 1], potionGroup[#potionGroup + 1] = row[2], row[2]
    end
end

local shared = Rekili:NewShared()

-- ITEMS-1 (L2145 m5): whether the class has a mana pool, for the simulation's mana refills: a read of `mana` on a class
-- without one logs the core's unknown key (a Warrior's or Rogue's custom priority naming a mana consumable).
shared:RegisterStateExpr("has_mana", function()
    return class.resources.mana ~= nil
end)

-- Keep the generic potion placeholder first so applying it never invents a real potion buff.
shared:RegisterAura("fake_potion", {
    duration = 30,
    max_stack = 1,
})

shared:RegisterAura("potion", {
    alias = aliases,
    aliasMode = "first",
    aliasType = "buff",
    duration = 30,
})

-- The APL verb `potion` (Core.lua resolves it to the chosen potion's action): an item only once a potion is chosen.
shared:RegisterAbility("potion", {
    name = "Potion", -- l10n: verbatim
    listName = "|T136243:0|t |cff00ccff[Potion]|r",
    cast = 0,
    cooldown = 300,
    gcd = "off",

    startsCombat = false,
    toggle = "potions",

    consumable = function()
        return state.args.potion or settings.potion
    end,
    item = function()
        if state.args.potion and class.abilities[state.args.potion] then
            return class.abilities[state.args.potion].item
        end
        if spec.potion and class.abilities[spec.potion] then
            return class.abilities[spec.potion].item
        end
    end,
    bagItem = true,

    handler = function()
        local use = class.specs[0].abilities.potion
        use = use and use.consumable

        if use and use ~= "global_cooldown" then
            class.abilities[use].handler()
            setCooldown(use, action[use].cooldown)
        end
    end,

    usable = function()
        return false, "no Forever potion is registered"
    end,

    copy = "potion_default",
})

-- Highest heal first: Major, Greater, Healthstone, Lesser, Minor; each as Improved Healthstone 2/2, 1/2, then plain.
local HEALTHSTONES =
    { 19013, 19012, 9421, 19011, 19010, 5510, 19009, 19008, 5509, 19007, 19006, 5511, 19005, 19004, 5512 }

local function haveItem(item)
    local n = GetItemCount(item)
    return not issecretvalue(n) and type(n) == "number" and n > 0
end

-- The first of `items` in the bags and true (the last and false when none: the keybind and icon lookups need an item).
-- A field read (`ability.item`) keeps only the first value.
local function inBags(items, requireUsable)
    for i = 1, #items do
        if haveItem(items[i]) and (not requireUsable or IsUsableItem(items[i])) then
            return items[i], true
        end
    end
    return items[#items], false
end

-- Forever item categories 4 and 1153 (WoWSims 123a7bd). The engine starts the used item's own
-- cooldown. Its siblings also lock when predicting a use or observing one with restricted item timers.
local sharedCooldown = {}
local conjuredGroup = { "healthstone", "mana_gem", "dark_rune", "demonic_rune" }
if usesTea then
    conjuredGroup[#conjuredGroup + 1] = "thistle_tea"
end
for _, group in ipairs({ potionGroup, conjuredGroup }) do
    for _, key in ipairs(group) do
        sharedCooldown[key] = group
    end
end

-- Only Tea has an individual cooldown longer than the category. Its lock
-- must not shorten five minutes to two. The other members use setCooldown
-- even when disabled, since lockCooldown reads the toggle-adjusted timer.
local function holdOthers(key, set, lock)
    local group = sharedCooldown[key]
    for i = 1, group and #group or 0 do
        local other = group[i]
        if other ~= key then
            if other == "thistle_tea" then
                lock(other, 120)
            else
                set(other, 120)
            end
        end
    end
end

local function readyInBags(item)
    return haveItem(item) and IsUsableItem(item)
end

local function spellPotion(key, item, spell, duration, creature)
    local aura = { id = spell, duration = duration, max_stack = 1 }
    local items, spells = { item }, { spell }
    -- Jasnah spends this action in the APL. Lower ranks must go through
    -- the same resource and burst checks as the level 55 bottle.
    if file == "MAGE" and key == "major_spellblasting_potion" then
        items = { item, 250936, 250935, 250934, 250933, 250932 }
        aura.copy = { 1251931, 1251924, 1251923, 1251922, 1251919 }
        spells = { spell, unpack(aura.copy) }
    end
    local function best()
        if #items > 1 then
            local id, have = inBags(items, true)
            if have then
                return id
            end
        end
        return item
    end
    if file ~= "MAGE" then
        aura.cdm = false
    end
    shared:RegisterAura(key, aura)
    local function effect(spread)
        return function()
            applyBuff(key)
            if item == 13442 then
                -- 45–75 rage. Only the observed cast tracks the roll's uncertainty.
                gain(60, "rage", spread)
            end
            holdOthers(key, setCooldown)
        end
    end
    shared:RegisterAbility(key, {
        cast = 0,
        cooldown = 120,
        gcd = "off",
        copy = spells,
        -- Resolve bag items on demand, like the mana restores below. A numeric
        -- item would be polled on every cooldown event even with empty bags.
        item = best,
        items = items,
        texture = #items > 1 and C_Item.GetItemInfoInstant and function()
            local _, _, _, _, icon = C_Item.GetItemInfoInstant(best())
            return icon or 0
        end or nil,
        bagItem = true,
        startsCombat = false,
        toggle = "potions",
        -- Mage packs already select these actions directly. Other classes
        -- get a separate HUD hint unless their priority opts into the item.
        supplyHint = file ~= "MAGE",
        nobuff = key,
        usable = function()
            return readyInBags(best()) and (not creature or target.creature_type == creature)
        end,
        handler = effect(),
        now = effect(15),
    })
end

for _, row in ipairs(potions) do
    if row[1] then
        spellPotion(row[2], row[3], row[4], row[5], row[6])
    end
end

-- Item category 24 lasts one minute. Locking rather than setting the other
-- cooldown preserves the Sapper's own five minutes through subsequent throws.
local function explosive(key, item, spell, cast, cooldown, other)
    local sapper = item == 10646
    shared:RegisterAbility(key, {
        cast = cast,
        cooldown = cooldown,
        gcd = "off",
        copy = { spell },
        item = function()
            return item
        end,
        items = { item },
        bagItem = true,
        supplyHint = true,
        startsCombat = true,
        toggle = "potions",
        -- 13241 hits the user for 500 +/- 125 before modifiers. Reserve
        -- the full base roll and require a known, healthy player.
        usable = sapper
                and function()
                    return health and health.known and health.current > 625 and health.pct >= 50 and readyInBags(item)
                        or false
                end
            or function()
                return readyInBags(item)
            end,
        handler = function()
            lockCooldown(other, 60) -- luacheck: ignore 113 (the simulation's verb)
            if sapper then
                spend(500, "health")
            end
        end,
        now = function()
            -- Actual player health comes from the client.
            lockCooldown(other, 60) -- luacheck: ignore 113 (the belief's verb)
        end,
    })
end
explosive("goblin_sapper_charge", 10646, 13241, 0, 300, "saf_t_clever_dynamite")
explosive("saf_t_clever_dynamite", 260814, 1269282, 1, 60, "goblin_sapper_charge")

-- Cache inventory-only selections, including an empty bag, until the engine yields
-- or finishes this Update. A rank selected by usability must stay live.
local bagScan = shared.BagScan
local function bagReader(items, requireUsable)
    if requireUsable then
        return function()
            return inBags(items, true)
        end
    end
    local lastScan, id, found
    return function()
        local scan = bagScan and bagScan.current
        if not scan or scan ~= lastScan then
            id, found = inBags(items)
            lastScan = scan
        end
        return id, found
    end
end

local healthstone = bagReader(HEALTHSTONES)

shared:RegisterAbility("healthstone", {
    name = itemName(5509, L["Healthstone"]),
    listName = "|T538745:0|t |cff00ccff[" .. itemName(5509, L["Healthstone"]) .. "]|r",
    cast = 0,
    cooldown = 120, -- Classic's shared Healthstone cooldown; the item's own is read in game (spec §7 Q5)
    gcd = "off",

    -- Each rank's use spell, including improved variants, in HEALTHSTONES order (WoWSims 123a7bd).
    copy = { 23477, 23476, 11732, 23475, 23474, 5723, 23473, 23472, 5720, 23471, 23470, 6263, 23469, 23468, 6262 },
    item = healthstone,
    items = HEALTHSTONES,
    bagItem = true,

    startsCombat = false,
    toggle = "defensives",

    usable = function()
        local item, inBags = healthstone()
        if not inBags then
            return false, "requires healthstone in bags"
        elseif not IsUsableItem(item) then
            return false, "healthstone on CD"
        elseif not health or health.current >= health.max then
            return false, "must be damaged"
        end
        return true
    end,

    now = function()
        holdOthers("healthstone", setCooldown, lockCooldown) -- luacheck: ignore 113 (the context's verb)
    end,
    handler = function()
        gain(0.25 * health.max, "health")
        holdOthers("healthstone", setCooldown, lockCooldown) -- luacheck: ignore 113 (the context's verb)
    end,
})

-- (L1808, owner "Setting per line") the Healthstone line's player-health threshold, on every spec: the translator puts
-- the line in every pack (wowsims's Protection threshold, 30%)
local stoneOption = shared:HealthOption("healthstone")
stoneOption.item = 5509 -- the settings page draws the item (icon + name)
shared:RegisterSetting("healthstone_health", 30, stoneOption)

-- The healing potions (L1808: under Defensives, the owner's 2026-10-21 ruling for health consumables), best first:
-- item IDs, heals and cooldowns from the wowsims pin's db.json and spelldata (ab0f00e4fc; ItemSparse rows): Major
-- 1050-1750, Restored (level 60) 30% of the maximum, Superior and Combat 700-900, Greater, Healing (and its Perishable
-- twin), Lesser, Minor. Every one's on-use is category 4, 120 s, the Major Mana Potion's too: a use starts the other's
-- cooldown in the simulation (the client's item cooldown says it in game). shortcut: Restored's 30% beats Major's
-- 1400 only above 4667 health; ordered by the typical pool, upgrade to a health-aware pick if a tank asks.
local HEALING_POTIONS = { 13446, 282011, 3928, 18839, 1710, 929, 268883, 858, 268882, 118, 268881 }

local healingPotion = bagReader(HEALING_POTIONS)

shared:RegisterAbility("healing_potion", {
    name = itemName(929, L["Healing Potion"]),
    -- one name for every rank, not the bags' item's
    listName = "|T136243:0|t |cff00ccff[" .. itemName(929, L["Healing Potion"]) .. "]|r",
    cast = 0,
    cooldown = 120,
    gcd = "off",

    -- In HEALING_POTIONS order. Combat and the perishable variants
    -- share the spell of a regular rank (WoWSims 123a7bd).
    copy = { 17534, 1312698, 4042, 4042, 2024, 441, 441, 440, 440, 439, 439 },
    item = healingPotion,
    items = HEALING_POTIONS,
    bagItem = true,

    startsCombat = false,
    toggle = "defensives",

    usable = function()
        local item, have = healingPotion()
        if not have then
            return false, "none in the bags"
        elseif not IsUsableItem(item) then
            return false, "not usable"
        elseif not health or health.current >= health.max then
            return false, "must be damaged"
        end
        return true
    end,

    handler = function()
        holdOthers("healing_potion", setCooldown)
    end,
    now = function()
        holdOthers("healing_potion", setCooldown)
    end,
})

-- the healing potion line's threshold, on every spec (rule 25 puts the line in every pack): 25%, the review's value
local potionOption = shared:HealthOption("healing_potion")
potionOption.item = 929
shared:RegisterSetting("healing_potion_health", 25, potionOption)

-- The mana and energy consumables (C12), best first: item IDs from ItemSparse (DB2 1.60.1.70338); each cooldown from
-- wowsims/forever's db.json (MIT, a reference only): the potion's own 2 min category, and the 2 min category the rune,
-- the tea and the gems share (Thistle Tea's own 5 min); Mana Agate's row is absent there and is taken as its ranks'.
-- Read in game (checkpoint). Offered while one is in the bags and the client calls it usable.
-- Under the Potions toggle (user ruling 2026-10-21: buff and resource consumables go under Potions, health ones under
-- Defensives); with Potions off their lines are skipped and the list falls through to the next.
-- A mana refill (`spells`, `mids`, `spreads`: by rank in `items` order, each item's use spell and that spell's
-- restore, mid +- spread; numbers for one rank) is the use spell's cast success, which the belief tracks (`copy`): the
-- `now` credits the rank the cast was (`cast_id`), the simulation's `handler` the best one in the bags. The roll is
-- unseen, so it credits the average (owner L969): the `now` puts the estimate at the midpoint and the floor and top at
-- the ends, the `handler` gains the midpoint. `worn`: an equipped item (offered only while worn, the core's `equipped`
-- test), also under Potions (owner L1235). `regenSeconds`: the seconds of casting regen the no-waste gate allows beside the top roll (wowsims `fits`: the potion and the rune, 5).
local function consume(key, items, cooldown, name, spells, mids, spreads, worn, regenSeconds)
    local best = bagReader(items, #items > 1)
    if type(spells) == "number" then
        spells, mids, spreads = { spells }, { mids }, { spreads }
    end
    local bySpell, byItem = {}, {} -- a use spell's and an item's rank
    for r = 1, spells and #spells or 0 do
        bySpell[spells[r]], byItem[items[r]] = r, r
    end
    -- Only the lower-rank potion list includes Restored Mana Potion. Keep
    -- the fixed restores independent of a mana pool on Warriors and Rogues.
    local function fixedRestore()
        local r = bySpell[cast_id] or 1 -- luacheck: ignore 113 (the observed use spell)
        gain(mids[r], "mana", spreads[r])
        holdOthers(key, setCooldown, lockCooldown) -- luacheck: ignore 113 (the context's verb)
    end
    shared:RegisterAbility(key, {
        name = name,
        cast = 0,
        cooldown = cooldown,
        gcd = "off",
        copy = spells,

        item = worn and items[1] or best,
        -- A static item icon would keep showing the rank held at login after it was consumed.
        texture = #items > 1 and C_Item.GetItemInfoInstant and function()
            local _, _, _, _, icon = C_Item.GetItemInfoInstant((best()))
            return icon or 0
        end or nil,
        items = items,
        bagItem = not worn,

        startsCombat = false,
        toggle = "potions",

        usable = function()
            local item, have = items[1], true
            if not worn then
                item, have = best()
            end
            if not have then
                return false, "none in the bags"
            elseif #items == 1 and not IsUsableItem(item) then
                return false, "not usable"
            end
            -- L2136: a refill only when it cannot waste (wowsims's rule): its top roll fits under the max, a potion's
            -- and a rune's with 5 s of casting regen beside it; read at the ceiling, since the truth is at most `hi`
            -- ITEMS-1 (L2145 m5): a class with no mana pool (Warrior, Rogue) has nothing to refill, and its state env logs
            -- an unknown key on the read
            if spells and has_mana == false then -- luacheck: ignore 113 (the simulation's state expression; nil in the belief)
                return false, "no mana pool"
            end
            local pool = spells and mana -- luacheck: ignore 113 (the state env's mana pool, setfenv)
            if pool then
                local r = byItem[item] or 1
                local regen = (pool.active_regen or 0) * (regenSeconds or 0)
                local amount = mids[r] or pool.max / 5
                if pool.hi + amount + spreads[r] + regen > pool.max then
                    return false, "would waste mana"
                end
            end
            return true
        end,

        now = key == "mana_potion" and function()
            local r = bySpell[cast_id] or 1 -- luacheck: ignore 113 (the `now` context's read, Families/Now.lua)
            gain(mids[r] or mana.max / 5, "mana", spreads[r]) -- luacheck: ignore 113 (the cast's mana pool)
            holdOthers(key, setCooldown, lockCooldown) -- luacheck: ignore 113 (the context's verb)
        end or spells and fixedRestore or nil,
        handler = spells and function()
            local r = byItem[(best())] or 1
            gain(mids[r] or mana.max / 5, "mana") -- luacheck: ignore 113 (the simulation's mana pool)
            holdOthers(key, setCooldown, lockCooldown) -- luacheck: ignore 113 (the context's verb)
        end or nil,
    })
end

-- The restores: the wowsims pin's spelldata (e4ef929e54, sim/core/spelldata/spells_auto_gen.go; the DB2's rows), mid
-- +- mid * Variance / 2: 17531 Restore Mana 1800 +- 450 (1350-2250), 16666 Demonic Rune 1200 +- 300 (900-1500); the
-- gems' Replenish Mana 10058 1100 +- 100, 10057 850 +- 75, 10052 600 +- 50, 5405 400 +- 25, their cooldown the items'
-- on-use category 1153, 120 s (the pin's db.json; sim/mage/mana_gems.go), not the spells' 60 s category 30; Robe of
-- the Archmage's 18385 500 +- 125, its item's on-use 300 s (db.json).
consume("major_mana_potion", { 13444 }, 120, nil, 17531, 1800, 450, nil, 5)
if usesMana then
    -- Superior and Combat share a spell, as do Lesser and Full Moonshine.
    -- Restored has no fixed midpoint (false). It gives 20% of maximum
    -- mana at use time, with no spread.
    consume(
        "mana_potion",
        { 13443, 18841, 282013, 6149, 3827, 3385, 1072, 2455 },
        120,
        "Mana Potion",
        { 17530, 17530, 1312702, 11903, 2023, 438, 438, 437 },
        { 1200, 1200, false, 800, 520, 320, 320, 160 },
        { 300, 300, 0, 100, 65, 40, 40, 20 },
        nil,
        5
    )
end
consume("demonic_rune", { 12662 }, 120, nil, 16666, 1200, 300, nil, 5)
-- Dark Rune (TR-A, L2234): Demonic Rune's numbers at 09ff1b358c (use spell 27869 1200 +- 300; item 20520, 120 s)
consume("dark_rune", { 20520 }, 120, nil, 27869, 1200, 300, nil, 5)
-- Item 7676 uses 9512, a flat 100 energy. The ability's own five minutes
-- and category 1153 come from the item, not the spell's one-minute category.
if usesTea then
    local function teaEffect()
        return function()
            gain(100, "energy")
            holdOthers("thistle_tea", setCooldown)
        end
    end
    shared:RegisterAbility("thistle_tea", {
        cast = 0,
        cooldown = 300,
        gcd = "off",
        copy = { 9512 },
        item = function()
            return 7676
        end,
        items = { 7676 },
        bagItem = true,
        startsCombat = false,
        toggle = "potions",
        form = file == "DRUID" and "cat_form" or nil,
        usable = function()
            return readyInBags(7676)
        end,
        handler = teaEffect(),
        now = teaEffect(),
    })
end
consume( -- Ruby, Citrine, Jade, Agate
    "mana_gem",
    { 8008, 8007, 5513, 5514 },
    120,
    "Mana Gem",
    { 10058, 10057, 10052, 5405 },
    { 1100, 850, 600, 400 },
    { 100, 75, 50, 25 }
)
consume("robe_of_the_archmage", { 14152 }, 300, nil, 18385, 500, 125, true)
