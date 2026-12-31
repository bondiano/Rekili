-- Run from the repository root with .lj/bin/lua -joff tools/bench_training.lua.
-- Model the RK1 writer's 24,000-row ring with and without its archive callback.
package.path = "./src/Rekili/?.lua;./tests/?.lua;./?.lua;" .. package.path
local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local H = headless.new({ character = mage.ArcaneFire.character() })
assert(#H.loadErrors == 0, H.loadErrors[1])
assert(headless.cycle(H, H.ctl.now + 0.2))
local A = H.ns.RaidArchive
local status = H.Rekili.Engine.Output.status
local trace = assert(H.ns.DecisionTrace.Last().trace)
H.ns.Facade.GetInstanceInfo = function()
    return "", "raid", 7, nil, nil, nil, nil, 101
end
local phases = { "SHOW", "SENT", "START", "SUCCESS", "AURA" }
local keys = { "arcane_blast", "arcane_missiles", "fire_blast" }
local spells = { 1239700, 5143, 2136 }
local details = { trace = trace, gcd = 0, castMS = 0, fire = 3500 }
local N, evenings, seeks = 30000, 3, 20000
local function run(archive)
    local f = { "RK1", 0, 0, "20260101000000", "", "", "", "", "", "", "", "1750", "3000", "", "", "" }
    local ring = {}
    local function write(event)
        f[2], f[5] = f[2] + 1, event
        ring[(f[2] - 1) % 24000 + 1] = table.concat(f, "|")
        if archive then
            A.Record(f, true, true, status.packName)
        end
    end
    collectgarbage("collect")
    local before, t = collectgarbage("count"), os.clock()
    local analysis, work, slices = 0, 0, 0
    for night = 1, evenings do
        f[6], f[7], f[8], f[9], f[10], f[11], f[16] = "", "", status.specID, "", "", "", ""
        write("BEGIN")
        for i = 1, N do
            local phase = (i - 1) % 5 + 1
            local cast = math.floor((i - 1) / 5)
            local k = cast % 3 + 1
            f[3] = f[3] + 300
            f[6], f[7] = phase == 1 and "Primary" or "", phase > 1 and phase < 5 and cast + 1 or ""
            f[8], f[9] = phase < 5 and spells[k] or "", phase == 1 and keys[k] or ""
            f[10], f[11] = phase == 1 and 182 or "", phase == 1 and f[3] + 100 or ""
            if phase == 1 then
                f[16] = "400625=" .. k .. "@" .. (f[3] + 4000) .. ",400589=1@" .. (f[3] + 3000)
                details[1], details[2], details[3], details[4] =
                    keys[k], keys[k % 3 + 1], keys[(k + 1) % 3 + 1], keys[k]
            end
            write(phases[phase])
            if phase == 1 and archive then
                A.Snapshot(details)
            end
        end
        local start = os.clock()
        f[3] = f[3] + 300
        write("END")
        if archive then
            A.EndSession()
        end
        analysis = analysis + os.clock() - start
        if archive then
            local deferred = os.clock()
            repeat
                slices = slices + 1
            until not H.ns.Learning.Step()
            work = work + os.clock() - deferred
        end
    end
    local elapsed = os.clock() - t - work
    if archive then
        print(
            string.format("Deferred analysis: %.3f s over %d slices, mean %.3f ms", work, slices, 1000 * work / slices)
        )
    end
    collectgarbage("collect")
    assert(#ring == 24000)
    print(
        string.format(
            "%-4s %.3f s incl. %.3f s for END boundaries; %.3f us/event excl. END; %.2f MiB retained incl. ring",
            archive and "on" or "off",
            elapsed,
            analysis,
            (elapsed - analysis) * 1e6 / f[2],
            (collectgarbage("count") - before) / 1024
        )
    )
end
run(false)
run(true)
assert(#A.Sessions() == 3)
for _, night in ipairs(A.Sessions()) do
    local p = night.pulls[1]
    assert(#p.rows == N + 2 and A.At(p, 0).event == "BEGIN" and A.At(p, p.durationMS).event == "END")
end
local oldest = A.Sessions()[1].pulls[1]
local t = os.clock()
for i = 1, seeks do
    local ms = i * 7919 % oldest.durationMS
    local point = assert(A.At(oldest, ms))
    assert(point.ms <= ms and ms - point.ms < 300)
end
print(string.format("%d lookups %.3f us each", seeks, (os.clock() - t) * 1e6 / seeks))

-- Count bytes of an explicit-key, whitespace-free Lua table literal. The
-- client's indentation, index comments and choice of array syntax may differ.
local function bytes(v)
    if type(v) == "string" then
        return #string.format("%q", v)
    end
    if type(v) ~= "table" then
        return #tostring(v)
    end
    local n = 2
    for key, value in pairs(v) do
        n = n + 4 + bytes(key) + bytes(value)
    end
    return n
end
print(
    string.format(
        "3 evenings, %d rows, %d-byte trace, %.2f MiB archive literal",
        evenings * (N + 2),
        #trace,
        bytes(H.env.RekiliRaidArchive) / 1048576
    )
)
assert(#H.errors == 0, H.errors[1])
