local _, ns = ...
-- UI/Kit/Style.lua (UI kit core, lane B): the kit's one theme table of tokens, the style merge and the style
-- validator. Pure Lua, no frames: busted loads it alone. Each kit control has a default style from its type; an owner
-- overrides only what it needs (no cascade). The validator rejects an unknown key, a key not built yet, an unknown
-- token and a wrong value type, so a typo is an error instead of a silent no-op (review 2.3).

local K = ns.UIKit or {}
ns.UIKit = K

local type, pairs, floor, format = type, pairs, math.floor, string.format

-- Settings, editors and the optional class companion share the same color
-- references. The skin callback updates these in place, including the kit aliases.
local function rgb(hex)
    return { math.floor(hex / 65536) / 255, math.floor(hex / 256) % 256 / 255, hex % 256 / 255 }
end
local c = {
    bronze = rgb(0xEDC782),
    teal = rgb(0x8FCCBD),
    -- Preserve the distinction between two series even with one UI accent.
    seriesA = rgb(0x8FCCBD),
    seriesB = rgb(0xEDC782),
    selected = rgb(0x263B38),
    focus = rgb(0x5EE8D6),
    success = rgb(0x99D17A),
    alert = rgb(0xFF8F6B),
    base = rgb(0x1A1714),
    work = rgb(0x141310),
    card = rgb(0x1D1A17),
    control = rgb(0x25221D),
    hover = rgb(0x2E2B26),
    edge = rgb(0x4F473B),
    soft = rgb(0x332E26),
    divider = rgb(0x3B352E),
    text = rgb(0xF5EDDE),
    muted = rgb(0xBAB0A1),
}
c.gold, c.dim, c.line, c.box, c.bg, c.band = c.bronze, c.muted, c.divider, c.card, c.base, c.work
c.advanced, c.link, c.good = rgb(0xFF9F40), c.teal, c.success
K.Theme = {
    space = { xs = 2, s = 4, m = 8, l = 12, xl = 16, column = 32 },
    color = c,
    backdrop = { panel = { role = "card", inset = 1 } },
}

--- A spacing value in UI units: a token name or a number (nil: 0).
function K.Space(v)
    if type(v) == "number" then
        return v
    end
    return v and K.Theme.space[v] or 0
end

--- A colour token's { r, g, b } (nil for an unknown token).
function K.Color(token)
    return K.Theme.color[token]
end

-- The CSS vocabulary the kit documents but has not built (review 2.4): named, so the error says so.
local NOT_BUILT = { alignSelf = true, width = true, height = true, minWidth = true }

local function isSpace(v)
    return (type(v) == "number" and v >= 0) or (type(v) == "string" and K.Theme.space[v] ~= nil)
end

local function spaceError(key, v)
    if type(v) == "string" then
        return format("unknown spacing token '%s' in %s", v, key)
    end
    return format("%s must be a spacing token or a number >= 0", key)
end

local function oneOf(...)
    local set, names = {}, table.concat({ ... }, ", ")
    for i = 1, select("#", ...) do
        set[select(i, ...)] = true
    end
    return function(key, v)
        if not set[v] then
            return format("%s must be one of %s, not %s", key, names, tostring(v))
        end
    end
end

-- True when table `t` holds no key besides `...` (a misspelt sub-key is an error, not a silent no-op).
local function onlyKeys(t, ...)
    local ok = {}
    for i = 1, select("#", ...) do
        ok[select(i, ...)] = true
    end
    for k in pairs(t) do
        if not ok[k] then
            return false
        end
    end
    return true
end

-- One check per built key: nil when the value is good, else the message.
local CHECK = {
    layout = oneOf("stack", "grid"),
    direction = oneOf("row", "column"),
    align = oneOf("start", "center", "end", "stretch"),
    justify = oneOf("start", "center", "end", "between"),
    wrap = function(key, v)
        if type(v) ~= "boolean" then
            return key .. " must be true or false"
        end
    end,
    gap = function(key, v)
        if type(v) == "table" then
            if not onlyKeys(v, "row", "column") then
                return key .. " must be { row = space, column = space }"
            end
            if not (isSpace(v.row or 0) and isSpace(v.column or 0)) then
                return key .. " must be { row = space, column = space }"
            end
        elseif not isSpace(v) then
            return spaceError(key, v)
        end
    end,
    columns = function(key, v)
        if type(v) == "table" then
            if not (onlyKeys(v, "minWidth") and type(v.minWidth) == "number" and v.minWidth > 0) then
                return key .. " must be a whole number >= 1 or { minWidth = n > 0 }"
            end
        elseif not (type(v) == "number" and v >= 1 and v == floor(v)) then
            return key .. " must be a whole number >= 1 or { minWidth = n > 0 }"
        end
    end,
    span = function(key, v)
        if v ~= "full" and not (type(v) == "number" and v >= 1 and v == floor(v)) then
            return key .. ' must be a whole number >= 1 or "full"'
        end
    end,
    grow = function(key, v)
        if not (type(v) == "number" and v >= 0) then
            return key .. " must be a number >= 0"
        end
    end,
    border = function(key, v)
        if v == false then
            return
        end
        if type(v) ~= "table" or not onlyKeys(v, "size", "color") or not (type(v.size) == "number" and v.size >= 0) then
            return key .. " must be false or { size = n >= 0, color = token }"
        end
        if not K.Theme.color[v.color] then
            return format("unknown colour token '%s' in %s", tostring(v.color), key)
        end
    end,
    background = function(key, v)
        if v ~= false and not K.Theme.color[v] then
            return format("unknown colour token '%s' in %s", tostring(v), key)
        end
    end,
    backdrop = function(key, v)
        if v ~= false and not K.Theme.backdrop[v] then
            return format("unknown backdrop token '%s' in %s", tostring(v), key)
        end
    end,
    maxWidth = function(key, v)
        if not (type(v) == "number" and v > 0) then
            return key .. " must be a number > 0"
        end
    end,
}
local function edges(key, v)
    if type(v) == "table" then
        if #v ~= 4 then
            return key .. " must be a spacing value or { top, right, bottom, left }"
        end
        for i = 1, 4 do
            if not isSpace(v[i]) then
                return spaceError(key, v[i])
            end
        end
    elseif not isSpace(v) then
        return spaceError(key, v)
    end
end
CHECK.padding, CHECK.margin = edges, edges

--- true, or false and the first problem.
function K.ValidateStyle(style)
    if style == nil then
        return true
    end
    if type(style) ~= "table" then
        return false, "a style must be a table, not " .. type(style)
    end
    for key, v in pairs(style) do
        if NOT_BUILT[key] then
            return false, format("style key '%s' is not built yet", tostring(key))
        end
        local check = CHECK[key]
        if not check then
            return false, format("unknown style key '%s'", tostring(key))
        end
        local err = check(key, v)
        if err then
            return false, err
        end
    end
    return true
end

--- A new style: `defaults`' keys, then `override`'s (validated; raises on a bad one). Neither input is written.
function K.MergeStyle(defaults, override)
    local ok, err = K.ValidateStyle(override)
    if not ok then
        error("UI kit style: " .. err, 2)
    end
    local s = {}
    for k, v in pairs(defaults or {}) do
        s[k] = v
    end
    for k, v in pairs(override or {}) do
        s[k] = v
    end
    return s
end

--- { top, right, bottom, left } in UI units from a padding or margin value (`out` reused when given).
function K.Edges(v, out)
    out = out or {}
    if type(v) == "table" then
        out[1], out[2], out[3], out[4] = K.Space(v[1]), K.Space(v[2]), K.Space(v[3]), K.Space(v[4])
    else
        local n = K.Space(v)
        out[1], out[2], out[3], out[4] = n, n, n, n
    end
    return out
end
