"""Reproduce the Shadow and Guardian paired WoWSims comparison from the repository root.

Uses the unmodified exported JSON fixtures as the control. The alternative translates
the group rules to WoWSims actions. Lua target selection is exercised separately by
tests/Forever/group_rotation_spec.lua. No network or third party Python modules.
"""

import argparse
import copy
import csv
import json
import math
from pathlib import Path
import re
import statistics
import subprocess
import sys

INPUT = Path("tests/Forever/wowsims")
N = 1024


def check(lhs, op, rhs):
    return {"cmp": {"lhs": lhs, "op": "Op" + op, "rhs": {"const": {"val": str(rhs)}}}}


def group_rules(rows, cap):
    if cap:
        assert rows[8]["action"]["castSpell"]["spellId"]["spellId"] == 10947
        rows.insert(8, {"action": {
            "condition": check({"remainingTime": {}}, "Ge", "6s"),
            "multidot": {"maxDots": cap, "spellId": {"spellId": 10894, "rank": 8},
                         "maxOverlap": {"const": {"val": "0ms"}}},
        }})
        return
    assert [r["action"]["castSpell"]["spellId"]["spellId"] for r in rows[16:19]] == [1238070, 1235827, 9908]
    lacerate, swipe = copy.deepcopy(rows[17:19])
    group = check({"numberTargets": {}}, "Ge", 3)
    aura = {"sourceUnit": {"type": "CurrentTarget"}, "auraId": {"spellId": 1235827}}
    refresh = {"or": {"vals": [
        check({"auraNumStacks": aura}, "Lt", 5),
        check({"auraRemainingTime": aura}, "Lt", "7s"),
    ]}}
    lacerate["action"]["condition"]["and"]["vals"].extend([group, refresh])
    swipe["action"]["condition"] = group
    once = {"name": "early swipe", "actions": [{"castSpell": swipe["action"]["castSpell"]}]}
    rows[17:17] = [{"action": {"condition": group, "sequence": once}}, lacerate, swipe]


def request(targets, seconds, seed, cap, after, debug=False):
    spec = "priest_shadow" if cap else "druid_guardian"
    data = json.loads((INPUT / (spec + ".json")).read_text())
    data["simOptions"] = dict(iterations=1 if debug else N, randomSeed=str(seed), debug=debug, saveAllValues=True)
    encounter = data["encounter"]
    encounter["duration"] = seconds
    boss, = encounter["targets"]
    for _ in range(1, targets):
        add = dict(boss)
        if not cap:
            add.update(swingSpeed=0, minBaseDamage=0, parryHaste=False)
        encounter["targets"].append(add)
    if after:
        group_rules(data["raid"]["parties"][0]["players"][0]["rotation"]["priorityList"], cap)
    return data


def simulate(cli, requests):
    body = "".join(json.dumps(r) + "\n" for r in requests)
    run = subprocess.run([cli], input=body, stdout=subprocess.PIPE, text=True, check=True)
    results = [json.loads(line) for line in run.stdout.splitlines()]
    assert len(results) == len(requests)
    for result, req in zip(results, requests):
        assert not result.get("error"), result["error"]
        assert result["iterationsDone"] == req["simOptions"]["iterations"]
        assert abs(result["avgIterationDuration"] - req["encounter"]["duration"]) < 1e-5
    return results


def measure(data, seconds, cap):
    p = data["raidMetrics"]["parties"][0]["players"][0]
    metric, key = ("dps", "damage") if cap else ("threat", "threat")
    total = sum(t[key] for a in p["actions"] for t in a["targets"] if t["unitIndex"] == 0)
    casts = sum(t["casts"] for a in p["actions"] if a["id"].get("spellId") == (10894 if cap else 9908)
                for t in a["targets"])
    summary = dict(total=p[metric]["avg"], primary=total / N / seconds,
                   dps=p["dps"]["avg"], oom_s=p["secondsOomAvg"], casts=casts / N)
    return summary, p[metric]["allValues"]


def comparison(pair, spec, targets, seconds, seed, cap):
    (a, x), (b, y) = [measure(d, seconds, cap) for d in pair]
    assert len(x) == len(y) == N
    delta = [j - i for i, j in zip(x, y)]
    if targets == 1 or (not cap and targets < 3) or seconds == 6:
        assert not any(delta)
    row = dict(spec=spec, targets=targets,
               seconds=seconds, cap=cap or "", seed=seed, pairs=N, metric="DPS" if cap else "TPS")
    for key, old in a.items():
        row[key + "_before"] = old
        row[key + "_after"] = b[key]
        if key in ("total", "primary"):
            row[key + "_pct"] = 100 * (b[key] / old - 1)
    row["delta"] = statistics.mean(delta)
    row["delta_half95"] = 1.96 * statistics.stdev(delta) / math.sqrt(N)
    return {k: round(v, 4) if isinstance(v, float) else v for k, v in row.items()}


def compare(cli):
    seed = 24050131
    for targets, cap in [(1, 3), (2, 3), (3, 3), (5, 3), (5, 5), (1, 0), (2, 0), (3, 0)]:
        for seconds in ([6, 12, 30, 90, 180] if cap else [12, 60, 180]):
            pair = simulate(cli, [request(targets, seconds, seed, cap, v) for v in (False, True)])
            spec = "priest_shadow" if cap else "druid_guardian"
            yield comparison(pair, spec, targets, seconds, seed, cap)
            seed += 2000


def compare_wowhead(before, after):
    # Both versions use the same opener and kit. The earlier overlay has its
    # original lifetime test in Go and no additional "spread" rows after 15s.
    from shadow.model import request as wowhead_request

    seed = 24120131
    for targets in (1, 2, 3):
        for seconds in (30, 90, 180):
            new = wowhead_request(seconds, targets=targets, n=N, seed=seed)
            old = copy.deepcopy(new)
            rows = old["raid"]["parties"][0]["players"][0]["rotation"]["priorityList"]
            rows[:] = [r for r in rows if r.get("notes") != "spread"]
            pair = simulate(before, [old]) + simulate(after, [new])
            yield comparison(pair, "priest_shadow_wowhead", targets, seconds, seed, 3)
            seed += 2000


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", default="build/Resim/cli")
    parser.add_argument("--wowhead", nargs=2, metavar=("BEFORE", "AFTER"),
                        help="also run the two Shadow (Wowhead) binaries built from the original and new APL adapters")
    args = parser.parse_args()
    rows = list(compare(args.cli))
    if args.wowhead:
        rows.extend(compare_wowhead(*args.wowhead))
    for after in (False, True):
        sample = simulate(args.cli, [request(3, 60, 942713 + i, 0, after, True) for i in range(128)])
        times = []
        for result in sample:
            match = re.search(r"^\[([\d.]+)\].*Casting \{SpellID: 9908\}", result["logs"], re.M)
            if match:
                times.append(float(match[1]))
        print("after" if after else "before", len(times), "of 128, first Swipe median (s)",
              statistics.median(times) if times else "n/a", file=sys.stderr)
    writer = csv.DictWriter(sys.stdout, fieldnames=rows[0], lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)


if __name__ == "__main__":
    main()
