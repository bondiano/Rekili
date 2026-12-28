// Optional, read-only accounting. APL and WoWSims raw healing are unchanged.
package restoration

import (
	"fmt"
	"os"
	"time"

	"github.com/wowsims/forever/sim/core"
)

// One independent, initially healthy recipient. Incoming damage is continuous
// plus a pulse at 6, 18, 30, ... seconds. Damage at a timestamp precedes heals.
type recipient struct {
	last    time.Duration
	deficit float64
}

func (u *recipient) heal(now time.Duration, amount, dps, pulse, capacity float64) float64 {
	pulses := func(t time.Duration) int64 { return int64((t + 6*time.Second) / (12 * time.Second)) }
	damage := dps*(now-u.last).Seconds() + pulse*float64(pulses(now)-pulses(u.last))
	u.last = now
	// A second healer covers lethal overflow, with no credit to the druid.
	u.deficit = min(capacity, u.deficit+damage)
	actual := min(u.deficit, amount)
	u.deficit -= actual
	return actual
}

func (r *RestorationDruid) registerEffectiveHealing() {
	if os.Getenv("DRUID_DAMAGE") != "1" {
		return
	}
	var raw, effective float64
	units := make(map[*core.Unit]*recipient)
	handle := func(_ *core.Aura, sim *core.Simulation, _ *core.Spell, result *core.SpellResult) {
		target := result.Target
		state := units[target]
		if state == nil {
			state = &recipient{}
			units[target] = state
		}
		raw += result.Damage
		// Player 0 is the caster. Player 1 is the APL's direct target.
		dps, pulse, capacity := 680., 2400., 7999.
		if r.Name == "raid" {
			if target == r.Env.Raid.AllPlayerUnits[1] {
				dps, pulse, capacity = 350, 1200, 7999
			} else {
				dps, pulse, capacity = 65, 720, 3999
			}
		}
		effective += state.heal(sim.CurrentTime, result.Damage, dps, pulse, capacity)
	}
	core.MakePermanent(r.RegisterAura(core.Aura{
		Label:               "Rekili effective healing",
		OnHealDealt:         handle,
		OnPeriodicHealDealt: handle,
		OnDoneIteration: func(_ *core.Aura, sim *core.Simulation) {
			fmt.Fprintln(os.Stderr, raw/sim.Duration.Seconds(), effective/sim.Duration.Seconds(), len(units))
			clear(units)
			raw, effective = 0, 0
		},
	}))
}
