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
