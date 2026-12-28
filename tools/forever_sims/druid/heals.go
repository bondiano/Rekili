// Restoration overlay for WoWSims Forever 123a7bd. EV-0274 documents the log fits.
package restoration

import (
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/spelldata"
	"github.com/wowsims/forever/sim/core/stats"
)

func (r *RestorationDruid) registerHeals() {
	t := r.Talents
	var bloom *core.Spell
	if t.Bloom {
		conf := spelldata.SpellConfig(&r.Unit, spelldata.MustFind(1328621), spelldata.Magic(core.ProcMaskSpellHealing), spelldata.Proc())
		// The talent aura has no defense type. Its expiry is a Nature heal.
		conf.DefenseType = core.DefenseTypeMagic
		conf.SpellSchool = core.SpellSchoolNature
		conf.BonusCoefficient = 0
		conf.Flags |= core.SpellFlagHelpful
		bloom = r.RegisterSpell(conf).Spell
	}

	var hots []*core.Spell
	for _, id := range []int32{5188, 9889, 9841, 8941, 9858, 1238215} {
		growth := id == 1238215
		regrowth := id == 8941 || id == 9858
		if growth && !t.WildGrowth {
			continue
		}
		row := spelldata.MustFind(id)
		conf := spelldata.SpellConfig(&r.Unit, row, spelldata.Magic(core.ProcMaskSpellHealing))
		conf.Flags |= core.SpellFlagHelpful
		// Native class flags implement Genesis, Nature's Splendor and Naturalist.
		conf.DamageMultiplier *= 1 + .02*float64(t.GiftOfNature)
		if id == 9841 {
			conf.DamageMultiplier *= 1 + .05*float64(t.ImprovedRejuvenation)
		}
		if regrowth {
			conf.BonusCritPercent += 10 * float64(t.ImprovedRegrowth)
		}
		share := core.HealCoefficientShare(r.Level, int32(row.MaxLevel))
		conf.BonusCoefficient *= share
		heal, tick := row.HealEffect(), row.PeriodicEffect()
		var registered *core.Spell
		if tick != spelldata.NilEffect {
			conf.Hot = spelldata.DotConfig(row, tick, spelldata.RankLabel(row, &r.Unit))
			conf.Hot.BonusCoefficient *= share
			conf.Hot.OnTick = func(sim *core.Simulation, target *core.Unit, dot *core.Dot) {
				amount := tick.Average()
				if growth {
					amount += float64(4-dot.TickCount()) * tick.Average() / 7
				}
				dot.Spell.CalcAndDealPeriodicHealing(sim, target, amount, dot.Spell.OutcomeTickHealingCrit)
				if !growth && bloom != nil && dot.TickCount() == dot.ExpectedTickCount() {
					bloom.CalcAndDealHealing(sim, target, r.GetStat(stats.Spirit), bloom.OutcomeHealingCrit)
				}
			}
			// The evaluated APLs maintain one rank per HoT until its final tick.
			if !growth {
				conf.ExtraCastCondition = func(_ *core.Simulation, target *core.Unit) bool {
					return target != nil && target.Type != core.EnemyUnit && !registered.Hot(target).IsActive()
				}
			}
		}
		conf.ApplyEffects = func(sim *core.Simulation, target *core.Unit, spell *core.Spell) {
			if growth {
				for _, a := range r.Party.PlayersAndPets {
					if member := &a.GetCharacter().Unit; member.IsEnabled() {
						spell.Hot(member).Apply(sim)
					}
				}
				return
			}
			if heal != spelldata.NilEffect {
				spell.CalcAndDealHealing(sim, target, heal.Roll(sim), spell.OutcomeHealingCrit)
			}
			if tick != spelldata.NilEffect {
				spell.Hot(target).Apply(sim)
			}
		}
		registered = r.RegisterSpell(conf).Spell
		if tick != spelldata.NilEffect && !growth {
			hots = append(hots, registered)
		}
	}
	if !t.Swiftmend {
		return
	}
	// Swiftmend takes the larger full HoT without consuming it. Even Regrowth
	// rank 5 uses the full coefficient here. Its bonus crit is not inherited.
	total := func(target *core.Unit) float64 {
		best := 0.0
		for _, hot := range hots {
			dot := hot.Hot(target)
			if !dot.IsActive() {
				continue
			}
			tick := spelldata.MustFind(hot.SpellID).PeriodicEffect()
			amount := (tick.Average() + tick.Coeff()*hot.HealingPower(target)) * float64(dot.ExpectedTickCount())
			best = max(best, amount*dot.CasterPeriodicHealingMultiplier())
		}
		return best
	}
	conf := spelldata.SpellConfig(&r.Unit, spelldata.MustFind(18562), spelldata.Magic(core.ProcMaskSpellHealing))
	conf.Flags |= core.SpellFlagHelpful
	conf.BonusCoefficient = 0
	conf.ExtraCastCondition = func(_ *core.Simulation, target *core.Unit) bool {
		return target != nil && target.Type != core.EnemyUnit && total(target) > 0
	}
	conf.ApplyEffects = func(sim *core.Simulation, target *core.Unit, spell *core.Spell) {
		spell.CalcAndDealHealing(sim, target, total(target)/spell.CasterHealingMultiplier(), spell.OutcomeHealingCrit)
	}
	r.RegisterSpell(conf)
}
