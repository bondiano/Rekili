"""Integration checks using the same WoWSims executable as the comparison."""
import csv
import gzip
import json
import math
import re
import statistics
import unittest

import model
import run


class Mage(unittest.TestCase):
    @classmethod
    def tearDownClass(cls):
        run.close()

    def test_lists_match_the_addon(self):
        self.assertEqual(model.load(), run.PROFILES)
        self.assertEqual(len(run.PROFILES), 10)
        known = json.loads((run.OUT / "known.json").read_text())
        for key, pack in run.PROFILES.items():
            self.assertIn(f"time+fight_remains<{pack['cutoff']}", pack["lists"]["consumables"][5][1])
            for mode in ("standard", "frontier"):
                frontier = mode == "frontier"
                actions = model.flatten(pack, frontier)
                ids = model.variables(key, pack, frontier, known[key])
                for act, cond, clip in actions:
                    self.assertTrue(model.translate(cond, ids))
                    if clip:
                        self.assertTrue(model.translate(clip, ids))
                self.assertEqual(any(a == "mana_gem" for a, _, _ in actions), not frontier)
                self.assertFalse(any(a.endswith("_action_list") for a, _, _ in actions))
                if frontier:
                    area = {"arcane_explosion", "flamestrike", "blizzard", "blast_wave"}
                    self.assertFalse(any(a in area for a, _, _ in actions), key)

    def test_unmapped_expressions_fail(self):
        with self.assertRaises(KeyError):
            model.translate("unknown_spell.ready", {})
        with self.assertRaises(ValueError):
            model.translate("time%3", {"time": "s.now()"})

    def test_actions_and_precasts(self):
        openers = dict(fire=18809, frost=13033, arcane=1326082)
        for key, pack in run.PROFILES.items():
            for mode in ("standard", "frontier"):
                for targets in (1, 4):
                    d = run.request(key, mode, 120, targets, 1, 780231, "shipped", True)
                    log = run.simulate(d)["logs"]
                    failures = [line for line in log.splitlines() if "failed to cast" in line]
                    if (key, mode) == ("jasnah_pure_arcane", "frontier"):
                        # Frontier keeps its single-target queue even with four enemies.
                        # The preceding Blast gains a stack after queueing. Its new
                        # cost exceeds the remaining mana. WoWSims must immediately
                        # re-evaluate the list and spend the free Missile Barrage
                        # or fall back to Fireball R1 when there is no proc.
                        self.assertEqual(len(failures), 1)
                        self.assertIn("{SpellID: 1239700} failed to cast: not enough mana", failures[0])
                        tick = failures[0].split()[0]
                        events = [line for line in log.splitlines() if line.startswith(tick)]
                        i = events.index(failures[0])
                        self.assertTrue(any("Queueing up {SpellID: 1239700}" in x for x in events[:i]))
                        stacks, fallback = {
                            1: ("0 --> 1", "Casting {SpellID: 10212} (Cost = 0.000"),
                            4: ("3 --> 4", "Casting {SpellID: 133} (Cost = 30.000"),
                        }[targets]
                        self.assertTrue(any("{SpellID: 400573} stacks: " + stacks in x for x in events[:i]))
                        self.assertIn(fallback, events[i + 1])
                    else:
                        self.assertEqual(failures, [], (key, mode, targets))
                    casts = [int(i) for i in re.findall(r"Casting \{SpellID: (\d+)\} .*?APL:", log)]
                    first = openers[pack["spec"]]
                    if mode == "standard":
                        if key == "jasnah_pure_arcane":
                            first = 1239700
                        elif key == "jasnah_arcane_pyroblast" and targets > 1:
                            first = 10216
                    self.assertEqual(casts[0], first, (key, mode, targets))
                    self.assertGreater(len(casts), 10)
                    if pack["spec"] == "frost":
                        if targets == 1:
                            self.assertIn("Queueing up {SpellID: 1240047}", log)
                        else:
                            self.assertEqual(10187 in casts, mode == "standard")
                        if targets == 1 and key.endswith(("no_wc", "incineration")):
                            self.assertNotIn(10161, casts)
                    if key == "jasnah_scorch_aoe":
                        self.assertNotIn(1239700, casts)
                        self.assertNotIn(10212, casts)
                        if targets == 4:
                            self.assertEqual(13021 in casts, mode == "standard")
                    if key == "jasnah_frostfire" and targets == 1:
                        self.assertIn(1237313, casts)
                        self.assertNotIn(11129, casts)

    def test_bag_items_and_shared_cooldowns(self):
        for mode in ("standard", "frontier"):
            req = run.request("jasnah_frost_9_5_37", mode, 360, 1, 1, 817239, "shipped", True)
            log = run.simulate(req)["logs"]
            casts = [(float(t), int(i)) for t, i in re.findall(r"^\[([.\d]+)\].*?Casting \{ItemID: (\d+)\}", log, re.M)]
            for family in ((8008, 8007, 5513, 5514, 20520), (13444, 250937)):
                selected = [(t, i) for t, i in casts if i in family]
                self.assertGreaterEqual(len(selected), 2)
                for (a, _), (b, _) in zip(selected, selected[1:]):
                    self.assertGreaterEqual(b-a, 119.99)
            self.assertIn(8008, dict((i, t) for t, i in casts))
            self.assertNotIn(250937, [i for t, i in casts])
            self.assertEqual(any(i == 14152 for _, i in casts), mode == "standard")

    def test_mode_and_area_cutoffs(self):
        for mode, targets, boundary in (("standard", 1, 110), ("frontier", 1, 100),
                                        ("standard", 3, 65), ("frontier", 4, 65)):
            for sec in (boundary - 1, boundary):
                d = run.request("jasnah_frost_18_0_33", mode, sec, targets, 64, 433, "shipped")
                a = run.simulate(d)
                self.assertEqual(a["uses"].get("250937", 0)>0, sec<boundary, (mode, targets, sec))
        for sec in (90, 105, 120, 151):
            d = run.request("jasnah_frost_no_wc", "frontier", sec, 4, 64, 433, "shipped")
            self.assertEqual(run.simulate(d)["uses"].get("250937",0)>0, 105<=sec<=150)

    def test_trainer_ranks_and_school(self):
        for mode in ("standard", "frontier"):
            d = run.request("jasnah_pure_arcane", mode, 150, 1, 4, 31452, "shipped")
            p = model.player(d)
            self.assertEqual(p["consumables"]["elixirIds"][-1], 6373 if mode=="frontier" else 17708)
            uses = run.simulate(d)["uses"]
            self.assertEqual("10181" in uses, mode == "standard")
            self.assertTrue({"25304", "25306", "25345"}.isdisjoint(uses))


def audit():
    """Recalculate means, paired intervals and cast counts in every CSV row."""
    for phase in ("grid", "confirm", "area", "edges", "holdout", "recheck", "school", "shipped"):
        with (run.OUT / (phase+".csv")).open() as src:
            rows = iter(csv.DictReader(src))
            count, trials = 0, 0
            for key, mode, sec, targets, n, seed, labels in run.jobs(phase):
                path = run.OUT / phase / f"{key}-{mode}-{sec}-{targets}-{seed}.json.gz"
                raw = json.loads(gzip.decompress(path.read_bytes()))
                assert list(raw) == labels
                base = raw[labels[0]]["values"]
                for label in labels:
                    row = next(rows)
                    sample = raw[label]
                    vals = sample["values"]
                    assert (row["key"], row["mode"], row["label"]) == (key, mode, label)
                    assert tuple(int(row[x]) for x in ("sec","targets","n","seed")) == (sec, targets, n, seed)
                    assert len(vals)==n and min(vals)>0 and all(map(math.isfinite, vals))
                    diffs = [x-y for x, y in zip(vals, base)]
                    assert math.isclose(float(row["dps"]), statistics.mean(vals), rel_tol=1e-8)
                    assert math.isclose(float(row["delta"]), statistics.mean(diffs), abs_tol=1e-9)
                    assert math.isclose(float(row["ci"]), 1.96*statistics.stdev(diffs)/math.sqrt(n), abs_tol=1e-9)
                    for item in (i for i in row if i.isdigit()):
                        assert math.isclose(float(row[item]), sample["uses"].get(item,0))
                    count += 1
                    trials += n
            assert next(rows, None) is None
            print(phase, count, trials)


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["--audit"]:
        audit()
    else:
        unittest.main()
