#!/usr/bin/env bash
# Fails when the engine reaches into the UI (restructure plan, Task 4): the engine publishes through Engine.Output and
# raises hooks; it never names a display frame (RekiliDisplay*), the UI's namespace (ns.UI.) or its DisplayPool.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0
engine=(
    src/Rekili/Engine/Sim/{Core,State,Targets,Scripts}.lua
    src/Rekili/Engine/Sim/{AuraEffects,AuraSnapshot,AuraState,ActionAvailability,ActionReadiness}.lua
    src/Rekili/Engine/Sim/{Bindings,Events,GearEvents,CastEvents,UnitEvents,CombatLogEvents}.lua
    src/Rekili/Engine/{Output,Registry,Snapshot,Driver}.lua
)
for f in "${engine[@]}"; do
    [ -f "$f" ] || { echo "missing engine file: $f (renamed? update this list)"; fail=1; }
done
hits=$(grep -nE 'RekiliDisplay|ns\.UI\.|DisplayPool' "${engine[@]}")
[ -n "$hits" ] && { echo "$hits"; fail=1; }
# Profile port (Task 6): no engine file names the AceDB profile; the engine reads Engine.settings, which Options fills
# through Engine.Configure(profile). `self.DB.` with the dot, so Scripts' own `self.DB[ id ]` passes; comment lines
# pass. Exempt: Settings.lua, whose Configure takes the profile.
hits=$(grep -rnE 'Rekili\.DB\b|self\.DB\.|\.profile\b' src/Rekili/Engine --include='*.lua' |
    grep -vE '^[^:]+:[0-9]+:[[:space:]]*--|^src/Rekili/Engine/Settings\.lua:')
[ -n "$hits" ] && { echo "$hits"; fail=1; }
# UI/Options direction (Task 5): the UI, Options, Integrations/ and Rekili.lua read the engine only through Engine.Registry, the
# commands and Engine.Output, never the driver frame (ns.EngineFrame). `state.`/`class.` not after `.` or a name char,
# so `self.state` and `classes` pass.
# Exempt: Rekili.lua's definitions of Rekili.Class/Rekili.State, DevTools' generated-text line, and DisplayPool in
# UI.lua (which owns it).
ui=(src/Rekili/UI/UI.lua src/Rekili/UI/Resolve.lua src/Rekili/UI/Styles.lua src/Rekili/UI/Styles/*.lua src/Rekili/UI/Truth.lua src/Rekili/Options/*.lua src/Rekili/Integrations/*.lua src/Rekili/Rekili.lua)
hits=$(grep -nE '(^|[^.[:alnum:]_])(state[.:]|class\.)|Rekili\.State\b|Rekili\.Class\b|\bns\.queue|ns\.getNumberTargets|VirtualStateInternal|DisplayPool|RekiliDisplay[A-Za-z]*\.(RecommendationsStr|NewRecommendations|activeThread)|RekiliEngine\b|ns\.EngineFrame' "${ui[@]}" |
    grep -vE '^src/Rekili/Rekili\.lua:[0-9]+:Rekili\.(Class|State) = |^src/Rekili/Options/DevTools\.lua:[0-9]+:    self:Append\( "local class, state = Rekili\.Class, Rekili\.State" \)$|^src/Rekili/UI/UI\.lua:[0-9]+:.*Rekili\.DisplayPool\b')
[ -n "$hits" ] && { echo "$hits"; fail=1; }
[ $fail -eq 0 ] && echo "ok: the engine names no UI frame in ${#engine[@]} files and no profile; UI/Options read it through Engine in ${#ui[@]} files"
exit $fail
