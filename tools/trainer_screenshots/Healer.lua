-- Synthetic encounter modeled on tests/Forever/healer_evidence_spec.lua.
-- Feed requests through the archive so the score and replay come from Rekili.
-- luacheck: read globals A_Admin GetTime RekiliScreenshot
local ns = assert(RekiliScreenshot)
local archive, spec = ns.RaidArchive, "PRIEST:holy"
A_Admin.SetManualClock(GetTime())
A_Admin.SetPlayerLevel(60)
Rekili:SetSpecChoice("holy")
Rekili:TestSettleSpec()
A_Admin.AdvanceTime(0.1)

local seq = 0
local function record(ms, event, cast, id, advice)
    seq = seq + 1
    local fields =
        { "RK1", seq, ms, "", event, "", cast or "", id or "", "", "", "", 4200 - (cast or 0) * 155, 4800, "", "", "" }
    archive.Record(fields, nil, true, nil, nil, advice)
end
record(0, "BEGIN")
record(0, "BOSS", nil, 663)
for i = 1, 5 do
    local priority = i ~= 3
    record(i * 3600, "SENT", i, 2055, {
        spec = spec,
        mode = "raid",
        verdict = "observed",
        unit = "party2",
        spellID = 2055,
        castID = 2055,
        recipient = priority and "party2" or "party1",
        priority = priority,
        needPct = priority and 68 or 24,
        maxNeedPct = 68,
        deficit = 1360,
    })
    record(i * 3600 + 3000, "SUCCESS", i, 2055)
end
record(21500, "WIN", nil, 663)
record(21600, "END")
local pull = assert(archive.Recent())
assert(ns.Learning.Spec(pull) == spec, "Unexpected priest tree " .. tostring(pull.specKey))
local sent, success = archive.Point(pull, 7), archive.Point(pull, 8)
local correct, skill = ns.HealerAdvice.Observe(spec, sent, success)
assert(correct == false and skill == "triage")
local clip = assert(archive.Favorite(pull, sent.ms, sent.seq))
assert(ns.TrainerUI.Moment(clip):IsVisible())
