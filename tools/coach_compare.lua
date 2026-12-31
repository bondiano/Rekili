-- luacheck: globals describe it
-- Run this same file from both source trees with scripts/busted_lj.sh.
-- Each row compares a simulated player with the harness's truth-fed twin.
local loop = require("Game.harness.loop")
local duration = tonumber(os.getenv("COACH_SECONDS")) or 30
local fights = tonumber(os.getenv("COACH_FIGHTS")) or 1
local worlds = {
    { "warlock", "Affliction" },
    { "hunter", "MarksmanshipTurret" },
    { "paladin", "Retribution" },
    { "druid_loop", "Balance" },
    { "rogue", "Subtlety" },
    { "shaman", "Enhancement" },
    { "priest", "Shadow" },
    { "warrior", "Arms" },
    { "mage", "ArcaneFire" },
}

describe("class coach paired replay", function()
    for _, row in ipairs(worlds) do
        it(row[2], function()
            local module = require("Forever.helpers." .. row[1] .. "_world")
            local spec = row[1] == "warrior" and module or module[row[2]]
            local m = loop.tally(loop.new(spec), fights, { duration = duration, seed0 = 0, arm = "default" })
            local r = loop.summary(m)
            assert(m.A.time > 0 and m.both > 0)
            print(
                ("COACH,%s,%d,%d,%.5f,%d,%d,%.4f,%.4f,%.5f,%.5f"):format(
                    row[2],
                    fights,
                    duration,
                    m.A.damage / m.A.time,
                    m.agree,
                    m.both,
                    r.idleA,
                    r.flicker,
                    r.cpuMean,
                    r.cpuRatio
                )
            )
            io.stdout:flush()
        end)
    end
end)
