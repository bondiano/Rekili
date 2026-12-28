-- Load the addon's selector functions, supplying the cursor with Forever tree ranks.
local addon = {}
assert(loadfile("src/Rekili_JasnahMage/Priorities.lua"))("Rekili_JasnahMage", addon)
local count = 0
for row in io.lines() do
    local id, build, a, b, c, ranks = row:match("^(%S+) (%S+) (%d+) (%d+) (%d+) (.+)$")
    local cursor = {}
    for key, rank in ranks:gmatch("([%w_]+)=(%d+)") do
        cursor[key] = { rank = tonumber(rank) }
    end
    local selected, manual
    for _, pack in ipairs(addon.packs) do
        if pack.id == id and pack.build then
            assert(pack.build == build, id .. " talent profile differs from the addon")
        end
        if pack.matches then
            setfenv(pack.matches, { talent = cursor })
            if pack.matches(tonumber(a), tonumber(b), tonumber(c)) and (pack.first or not selected) then
                selected = pack.id
            end
        elseif pack.id == id then
            manual = pack.id
        end
    end
    assert((manual or selected) == id, id .. " selected " .. tostring(selected))
    count = count + 1
end
assert(count == #addon.packs)
