"""Integration checks against EV-0274 and EV-0020 combat log measurements."""

import json
import os
import re
import subprocess
import unittest

from build import OUT
from inputs import request


class Heals(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cli = subprocess.Popen([OUT/"cli"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        cls.traces = {}
        (OUT/"traces").mkdir(exist_ok=True)
        for profile, kit, timing in [
            ("tank", "base", "current"), ("raid", "base", "current"), ("legacy", "base", "current"),
            ("tank", "no_cleric", "current"), ("tank", "owl", "mender15"),
        ]:
            req = request(profile, 60, kit, timing, 1, 5678)
            req["simOptions"]["debug"] = True
            cls.cli.stdin.write(json.dumps(req).encode()+b"\n")
            cls.cli.stdin.flush()
            result = json.loads(cls.cli.stdout.readline())
            if result.get("error"):
                raise RuntimeError(result["error"])
            log = result["logs"]
            (OUT/"traces"/f"{profile}-{kit}.log").write_text(log)
            cls.traces[profile, kit] = log

    @classmethod
    def tearDownClass(cls):
        cls.cli.stdin.close()
        cls.cli.stdout.close()
        cls.cli.wait()

    def heals(self, spell, profile="tank", kit="base"):
        pattern = (r"\[([\d.]+)\].*?\{SpellID: %s\} \[DEBUG\] HealingPower: ([\d.]+), "
                   r"BaseHealing:([\d.]+), AfterCasterMods:([\d.]+), .*?AfterOutcome:([\d.]+)" % spell)
        rows = [tuple(map(float, m)) for m in re.findall(pattern, self.traces[profile, kit])]
        self.assertTrue(rows)
        for _, _, _, amount, final in rows:
            self.assertLess(min(abs(final-amount), abs(final-amount*1.5)), .14)
        return rows

    def test_effective_against_independent_log_replay(self):
        for profile in ("tank", "raid"):
            req = request(profile, 60, "base", "current", 1, 5678)
            result = subprocess.run([OUT/"cli"], env=dict(os.environ, DRUID_DAMAGE="1"),
                                    input=json.dumps(req).encode(), capture_output=True, check=True)
            raw, effective, count = map(float, result.stderr.split())
            # Replay the rounded combat log, with damage pulses as separate
            # events. The Go recorder uses unrounded times and amounts.
            events = re.findall(r"\[([\d.]+)\] \[[^]]+\] \[[^]]*\(#(\d+)\)\].*?for ([\d.]+) healing\.",
                                self.traces[profile, "base"])
            targets = {int(target) for _,target,_ in events}
            self.assertEqual(len(targets), count)
            recovered = 0
            for target in targets:
                if profile == "tank":
                    rate, pulse, maximum = 680, 2400, 8000
                elif target == 2:
                    rate, pulse, maximum = 350, 1200, 8000
                else:
                    rate, pulse, maximum = 65, 720, 4000
                timeline = [(float(time), float(value)) for time, i, value in events if int(i)==target]
                timeline.extend((time, -pulse) for time in range(6,60,12))
                hp, last = maximum, 0
                for time, value in sorted(timeline):
                    hp = max(1, hp - rate*(time-last))
                    last = time
                    recovered += max(0, min(value, maximum-hp))
                    hp = min(maximum, max(1, hp+value))
            self.assertAlmostEqual(raw, sum(float(v) for _,_,v in events)/60, delta=.01)
            self.assertAlmostEqual(effective, recovered/60, delta=.8)
            self.assertLess(effective, raw)

    def test_direct_and_costs(self):
        for profile, spell, cost, seconds in [("tank", 9858, 525, "1.961"), ("tank", 9889, 755, "2.941"),
                ("tank", 9841, 335, "0"), ("tank", 18562, 249, "0"), ("legacy", 5188, 190, "2.451"),
                ("raid", 1238215, 1050, "2.451"), ("raid", 8941, 250, "1.961")]:
            self.assertIn(f"Casting {{SpellID: {spell}}} (Cost = {cost}.000, Cast Time = {seconds}s",
                          self.traces[profile, "base"])
        for spell, low, high, coeff in [(9858, 965, 1077, .286), (9889, 1788, 2105, 1)]:
            _, power, raw, amount, _ = self.heals(spell)[0]
            self.assertTrue(low <= raw-power*coeff <= high)
            self.assertAlmostEqual(amount, raw*1.1, delta=.11)

    def test_hot_and_swiftmend(self):
        for kit, power in [("base", 556), ("no_cleric", 516)]:
            rejuv = self.heals(9841, "tank", kit)
            regrowth = self.heals(9858, "tank", kit)
            self.assertEqual([x[0] for x in rejuv[:5]], [4.96, 7.96, 10.96, 13.96, 16.96])
            self.assertEqual([x[0] for x in regrowth[1:10]], [4.96+3*i for i in range(9)])
            self.assertEqual(rejuv[0][1], power)
            self.assertAlmostEqual(rejuv[0][3], (161 + .2*power)*1.3915, delta=.06)
            expected = (142 + .071*power)*1.21
            self.assertAlmostEqual(regrowth[1][3], expected, delta=.06)
            self.assertAlmostEqual(self.heals(18562, "tank", kit)[0][3], expected*9, delta=.06)
            self.assertEqual([(x[0],x[3]) for x in self.heals(1328621,"tank",kit)[:2]], [(16.96,369), (28.96,369)])
        self.assertAlmostEqual(self.heals(8941,"raid")[1][3], (52+.071*.65*556)*1.21, delta=.06)
        self.assertAlmostEqual(self.heals(18562,"raid")[0][3], 5*(161+.2*556)*1.3915, delta=.06)

    def test_wild_growth_group(self):
        growth = self.heals(1238215,"raid")[:35]
        for i, (time, power, _, amount, _) in enumerate(growth):
            k = 1+i//5
            self.assertAlmostEqual(time, 2.45+k)
            self.assertAlmostEqual(amount, (97+.066*power+(4-k)*97/7)*1.21, delta=.06)

    def test_items_and_clearcasting(self):
        log = self.traces["tank","owl"]
        for stat in ['"SpellCritPercent": 2.000', '"MP5": 20.000', '"HealingPower": 88.000']:
            self.assertIn(stat,log)
        # Rejuvenation was applied before Mender. Its last tick reads the new power.
        rejuv = self.heals(9841,"tank","owl")
        self.assertEqual([r[1] for r in rejuv[:5]], [556,556,556,556,644])
        self.assertAlmostEqual(rejuv[4][3],(161+.2*644)*1.3915,delta=.06)
        self.assertEqual(rejuv[-1][1],556)
        free = self.traces["legacy","base"].split("Aura gained: {SpellID: 16870}")[1].split("Aura faded: {SpellID: 16870}")[0]
        self.assertIn("Completed cast {SpellID: 5188}",free)
        self.assertNotIn("Spent 190.000 mana",free)


if __name__ == "__main__":
    unittest.main()
