-- Six two-second excerpts at 15 fps. Each tile is the actual guide viewport,
-- stepped with the same OnUpdate and teacher cues as the interactive version.
-- luacheck: read globals A_Admin GetTime RekiliScreenshot RekiliCaptureScene
local G = assert(RekiliScreenshot.TrainingGuide)
local times = { 0.65, 2.7, 8.55, 13.5, 17.55, 22.5 }
local start = assert(times[tonumber(RekiliCaptureScene:sub(-1))])
A_Admin.SetManualClock(GetTime())
A_Admin.SetPlayerLevel(60)
Rekili:TestSelectPack("Jasnah Fireball/Arcane 16/32/3")
Rekili:TestSettleSpec()
A_Admin.AdvanceTime(0.1)
local root = RekiliScreenshot.Facade.CreateFrame("Frame", "RekiliLairFilm", UIParent)
root:SetSize(3580, 1464)
root:SetPoint("TOPLEFT")
root:SetFrameStrata("DIALOG")
for i = 0, 29 do
    local g = G.New(root)
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", root, "TOPRIGHT", 0, 0)
    local board = g.arena.frame
    board:ClearAllPoints()
    board:SetPoint("TOPLEFT", root, "TOPLEFT", i % 5 * 716, -math.floor(i / 5) * 244)
    G.Play(g, "MAGE:fire")
    local update = g:GetScript("OnUpdate")
    update(g, start + i / 15)
    g:SetScript("OnUpdate", nil)
    assert(g.arena.lair.enabled)
end
