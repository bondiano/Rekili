-- luacheck: read globals debug.setstacktaint
-- Older wow-ui-sim builds prepend debug.setstacktaint(...) to loadstring chunks.
-- Check an empty environment first so current builds keep Rekili's normal sandbox.
local probe = assert(loadstring("return true"))
local env = {}
setfenv(probe, env)
if not pcall(probe) then
    -- Preserve the simulator's taint tracking without exposing the full debug library.
    env.debug = { setstacktaint = debug.setstacktaint }
    assert(probe())
    Rekili.State.debug = env.debug
end

-- Changing the simulated character is fixture setup. AdvanceTime(6) still
-- delivers just one OnUpdate, even if settling talents needs another pass.
-- Finish the real rebuild before advancing the combat clock. A failed
-- rebuild must fail this test instead of leaving the next one half configured.
function Rekili:TestSettleSpec()
    for _ = 1, 2 do
        if not self.PendingSpecializationChange then
            return
        end
        self:SpecializationChanged()
    end
    assert(not self.PendingSpecializationChange, "Rekili specialization did not settle")
end

function Rekili:TestSelectPack(name)
    local pack = assert(rawget(self.DB.profile.packs, name), name)
    local spec = self.DB.profile.specs[pack.spec]
    if self.State.spec.id ~= pack.spec or spec.package ~= name or not spec.packManual then
        assert(self:ActivatePack(pack.spec, name), name)
    end
end
