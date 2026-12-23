-- Per-spec display settings live beside, and never modify, the rotation packs.
local _, ns = ...
local T = ns.Trackers
local L = ns.L
T.themeOrder = { "auto", "rekili", "ellesmere", "lunar" }
T.themeNames = {
    auto = L["Automatic"],
    rekili = "Rekili",
    ellesmere = "EllesmereUI",
    lunar = L["Moonlight"],
}
local registry, status = Rekili.Engine.Registry, Rekili.Engine.Output.status
T.byKey, T.first, T.limit = {}, {}, 8
for _, spec in ipairs(T.catalog) do
    T.byKey[spec.key] = spec
    T.first[spec.class] = T.first[spec.class] or spec
end

function T.Current()
    if not status.specID then
        return
    end
    return T.byKey[registry.SpecShareKey(status.specID)]
end

function T.Settings(db, spec)
    local p = db.profiles[spec.key]
    if not p then
        p = {}
        db.profiles[spec.key] = p
    end
    p.effects = p.effects or {}
    p.custom = p.custom or {}
    return p
end

function T.On(db, spec)
    if not spec or not db then
        return false
    end
    local p = db.profiles[spec.key]
    if p and p.enabled ~= nil then
        return p.enabled
    end
    return db.enabled
end

-- Returns the registered row or a player-defined one. Neither the row nor the
-- catalog is a place to store a style, since a spell can belong to several specs.
function T.Effect(spec, p, index)
    return spec.effects[index] or p.custom[index - #spec.effects]
end

local kinds = { buff = true, debuff = true, cooldown = true }
local function duplicate(spec, p, id, kind)
    for i = 1, #spec.effects + #p.custom do
        local e = T.Effect(spec, p, i)
        if e.kind == kind or (kind == "buff" and e.kind == "proc") then
            if e.id == id then
                return true
            end
            if e.ranks then
                for _, rank in ipairs(e.ranks) do
                    if rank == id then
                        return true
                    end
                end
            end
        end
    end
    return false
end

function T.Add(p, spec, id, kind)
    if not kinds[kind] or type(id) ~= "number" or id < 1 or id > 2147483647 or id ~= math.floor(id) then
        return
    end
    if #p.custom >= T.limit or duplicate(spec, p, id, kind) then
        return
    end
    local e = { key = kind .. "_" .. id, kind = kind, id = id, custom = true, duration = 15 }
    p.custom[#p.custom + 1] = e
    return e
end

function T.Remove(p, key)
    for i, e in ipairs(p.custom) do
        if key == e.key then
            p.effects[key] = nil
            table.remove(p.custom, i)
            return
        end
    end
end

-- Copy layout, shared spell overrides and custom effects. Destination-only
-- spells and the display's on/off choice stay with the destination.
function T.Copy(db, src, dest)
    local from, to = T.Settings(db, src), T.Settings(db, dest)
    if src == dest then
        return
    end
    local copy = ns.tableCopy(from)
    copy.enabled, copy.custom, copy.effects = to.enabled, {}, {}
    for _, e in ipairs(dest.effects) do
        local settings = to.effects[e.key]
        for _, other in ipairs(src.effects) do
            if other.key == e.key and other.id == e.id and other.kind == e.kind then
                settings = from.effects[e.key]
                break
            end
        end
        copy.effects[e.key] = ns.tableCopy(settings)
    end
    for _, e in ipairs(from.custom) do
        local added = T.Add(copy, dest, e.id, e.kind)
        if added then
            copy.effects[added.key] = ns.tableCopy(from.effects[e.key])
        end
    end
    db.profiles[dest.key] = copy
end

function T.Spend(e, active, press, now)
    if active ~= true or not press or (e.action ~= press and not (e.also and e.also[press])) then
        return false
    end
    local other = e.preserve and e.preserve[press]
    return not (other and now and ns.Facade.ObservedAura("player", other, false, now))
end

function T.Visible(c, active, amount, remaining, target)
    if active ~= true or c.hidden then
        return false
    end
    if c.target and c.target ~= "any" and c.target ~= target then
        return false
    end
    if (c.stacks or 0) > 0 and (not amount or amount < c.stacks) then
        return false
    end
    if (c.seconds or 0) > 0 and (not remaining or remaining > c.seconds) then
        return false
    end
    return true
end

function T.Enabled()
    local db = Rekili.DB and Rekili.DB.profile.trackers
    return T.On(db, T.Current())
end

local russian = _G.GetLocale() == "ruRU"
function T.Title(item)
    if not item then
        return ""
    end
    if item.custom then
        local info = ns.Facade.C_Spell.GetSpellInfo(item.id)
        return info and info.name or ("#" .. item.id)
    end
    return russian and item.ru or item.name
end

function T.Icon(effect)
    if effect.kind ~= "resource" then
        local texture = ns.Facade.C_Spell.GetSpellTexture(effect.id)
        if texture and texture ~= 0 and texture ~= 134400 then
            return texture
        end
    end
    return effect.icon or 134400
end

local palettes = {
    proc = { 1, 0.81, 0.34 },
    buff = { 0.64, 0.8, 1 },
    debuff = { 0.88, 0.65, 1 },
    cooldown = { 0.84, 0.88, 0.96 },
    mana = { 0.24, 0.6, 1 },
    energy = { 1, 0.84, 0.25 },
    rage = { 0.96, 0.32, 0.26 },
    combo_points = { 1, 0.43, 0.24 },
    heating_up = { 1, 0.57, 0.16 },
}
function T.Color(effect)
    return palettes[effect.key] or palettes[effect.kind] or palettes.buff
end

function T.Size(effect)
    if effect.kind == "cooldown" then
        return 28
    end
    if effect.kind == "resource" and effect.power ~= 4 then
        return 32
    end
    if effect.key == "arcane_blast" or effect.key == "heating_up" then
        return 44
    end
    return effect.kind == "proc" and 38 or 36
end
