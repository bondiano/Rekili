"""Reproduce the Hunter and Mage WoWSims paired APL tests from the project root.

Use --study to repeat the wider candidate search, including rejected variants.
The input fixtures are the original WoWSims profiles. The variants below change
only APL rows. All targets are stationary, stacked and live until the same end.
"""

import argparse
import concurrent.futures
import copy
import csv
import json
import math
import statistics
import subprocess
import sys
from pathlib import Path

HUNTERS = (
    "hunter_beast_mastery_turret",
    "hunter_marksmanship_turret",
    "hunter_survival_turret",
    "hunter_survival",
    "hunter_survival_melee",
)
MAGES = ("mage_arcane", "mage_arcane_fire", "mage_fire", "mage_frostfire", "mage_frost")
FIXTURES = Path("tests/Forever/wowsims")


def cmp(lhs, op, rhs):
    return {"cmp": {"op": "Op" + op, "lhs": {lhs: {}}, "rhs": {"const": {"val": rhs}}}}


def guard(row, cond):
    a = row["action"]
    if "condition" in a:
        cond = {"and": {"vals": [a["condition"], cond]}}
    a["condition"] = cond


def spell(row):
    a = row["action"]
    for k in ("castSpell", "multidot", "channelSpell"):
        if k in a:
            return a[k]["spellId"].get("spellId")


def change_hunter(rot, policy):
    rows = rot["priorityList"]
    if policy in ("multi_first", "multi_11"):
        volley = next(i for i, row in enumerate(rows) if spell(row) == 14295)
        multi = next(i for i, row in enumerate(rows) if spell(row) == 2643)
        if policy == "multi_first":
            rows.insert(volley, rows.pop(multi))
        else:
            shot = copy.deepcopy(rows[multi])
            shot["action"]["condition"] = cmp("numberTargets", "Ge", "4")
            guard(shot, cmp("remainingTime", "Ge", "11s"))
            rows.insert(volley, shot)
        return
    threshold = policy.split("_")[-1]
    matches = 0

    def apply(obj):
        nonlocal matches
        if isinstance(obj, list):
            for entry in obj:
                apply(entry)
        elif isinstance(obj, dict):
            if "action" in obj and spell(obj) in (13555, 13551):
                guard(obj, cmp("remainingTime", "Ge", threshold + "s"))
                matches += 1
            else:
                for v in obj.values():
                    apply(v)

    apply(rows)
    apply(rot.get("groups", []))
    assert matches > 0


def change_mage(rot, spec, policy):
    rows = rot["priorityList"]
    anchor = {
        "mage_arcane": 10212,
        "mage_arcane_fire": 10212,
        "mage_fire": 1239700,
        "mage_frostfire": 1237313,
        "mage_frost": 12472,
    }[spec]
    at = next(i for i, row in enumerate(rows) if spell(row) == anchor)
    if spec == "mage_frost":
        at -= 1
        assert "groupReference" in rows[at]["action"]
    fs = {"castSpell": {"spellId": {"spellId": 10216, "rank": 6}}}
    opener = {"action": {"sequence": {"name": "flamestrike opener", "actions": [fs]}}}
    minimum = 5 if policy == "flame_5" else 3
    guard(opener, cmp("numberTargets", "Ge", str(minimum)))
    guard(opener, cmp("remainingTime", "Ge", "9s"))
    guard(opener, cmp("currentManaPercent", "Ge", "50%"))
    rows.insert(at, opener)
    if policy == "flame_explosion":
        burst = {"action": {"castSpell": {"spellId": {"spellId": 10202, "rank": 6}}}}
        guard(burst, cmp("numberTargets", "Ge", "3"))
        guard(burst, cmp("currentManaPercent", "Ge", "50%"))
        rows.insert(at + 1, burst)


def request(spec, n, sec, policy, seed, count, close=False):
    data = json.loads((FIXTURES / (spec + ".json")).read_text())
    data["simOptions"] = {
        "iterations": count,
        "randomSeed": str(seed),
        "saveAllValues": True,
    }
    encounter = data["encounter"]
    encounter["duration"] = sec
    assert len(encounter["targets"]) == 1
    encounter["targets"] *= n
    player = data["raid"]["parties"][0]["players"][0]
    if close:
        player["distanceFromTarget"] = 5
    if policy != "base":
        if spec in HUNTERS:
            change_hunter(player["rotation"], policy)
        else:
            change_mage(player["rotation"], spec, policy)
    return data


def measure(d, count, sec):
    assert not d.get("error"), d["error"]
    assert d["iterationsDone"] == count and abs(d["avgIterationDuration"] - sec) < 1e-5
    p = d["raidMetrics"]["parties"][0]["players"][0]
    values = p["dps"]["allValues"]
    assert len(values) == count
    actions = p["actions"]

    def damage_to_main(unit):
        direct = sum(
            t["damage"]
            for a in unit["actions"]
            for t in a["targets"]
            if t["unitIndex"] == 0
        )
        return direct + sum(damage_to_main(pet) for pet in unit["pets"])

    dmg = damage_to_main(p)

    def casts_for(a):
        return max((t["casts"] for t in a["targets"]), default=0)

    def casts(*ids):
        return (
            sum(
                casts_for(a)
                for a in actions
                if a["id"].get("spellId") in ids and not a["id"].get("tag")
            )
            / count
        )

    return {
        "total": p["dps"]["avg"],
        "primary": dmg / count / sec,
        "oom_s": p["secondsOomAvg"],
        "sting": casts(13551, 13555),
        "multi": casts(2643),
        "volley": casts(14295),
        "flamestrike": casts(10216),
        "explosion": casts(10202),
    }, values


def run(cli, count, case):
    spec, n, sec, policies, seed, close = case
    records = [
        request(spec, n, sec, p, seed, count, close) for p in ["base", *policies]
    ]
    result = subprocess.run(
        [cli],
        input="".join(json.dumps(r) + "\n" for r in records),
        text=True,
        capture_output=True,
        check=True,
    )
    sims = [measure(json.loads(l), count, sec) for l in result.stdout.splitlines()]
    assert len(sims) == len(records)
    before, base = sims[0]
    rows = []
    for policy, (after, values) in zip(policies, sims[1:]):
        row = {
            "spec": spec,
            "targets": n,
            "seconds": sec,
            "policy": policy,
            "seed": seed,
            "pairs": count,
            "yards": records[0]["raid"]["parties"][0]["players"][0][
                "distanceFromTarget"
            ],
        }
        differences = [y - x for x, y in zip(base, values)]
        for key in before:
            row[key + "_before"] = before[key]
            row[key + "_after"] = after[key]
            if key in ["total", "primary"]:
                row[key + "_pct"] = 100 * (after[key] / before[key] - 1)
        row["delta"] = statistics.mean(differences)
        row["delta_half95"] = 1.96 * statistics.stdev(differences) / math.sqrt(count)
        rows.append(
            {k: round(v, 4) if isinstance(v, float) else v for k, v in row.items()}
        )
    return rows


def study_cases():
    seed = 5520001
    for spec in HUNTERS:
        for n in (1, 3):
            for sec in (6, 12, 30, 90, 180):
                yield spec, n, sec, ["sting_6", "sting_9"], seed, False
                seed += 2000
        if spec.endswith("turret"):
            for n in (1, 4, 5, 6, 8, 12):
                for sec in (12, 30, 90, 180):
                    yield spec, n, sec, ["multi_first"], seed, False
                    seed += 2000
    for index, spec in enumerate(HUNTERS[:3]):
        yield spec, 5, 6, ["multi_first"], 6200001 + index * 40000 + 30000, False
    for spec in MAGES:
        for n in (1, 3, 5):
            for sec in (12, 30, 90, 180):
                yield spec, n, sec, ["flame"], seed, False
                seed += 2000
        for n in (3, 5):
            for sec in (12, 30, 90):
                yield spec, n, sec, ["flame_explosion"], seed, True
                seed += 2000


def release_cases():
    # Keep seeds for directly comparable study rows. The added short-pull and
    # below-threshold controls have their own non-overlapping seeds.
    seeds = {
        (spec, n, sec): seed
        for spec, n, sec, policies, seed, close in study_cases()
        if policies in (["multi_first"], ["flame"])
    }
    new_seed = 6200001
    for spec in (*HUNTERS[:3], *MAGES[:4]):
        policy = (
            "multi_11"
            if spec in HUNTERS
            else "flame_3"
            if spec == "mage_arcane"
            else "flame_5"
        )
        for n in (1, 3, 4, 5):
            for sec in (6, 12, 30, 90, 180):
                yield spec, n, sec, [policy], seeds.get((spec, n, sec), new_seed), False
                new_seed += 2000


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", default="build/Resim/cli")
    parser.add_argument("--iterations", type=int, default=1024)
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument(
        "--study",
        action="store_true",
        help="repeat the candidate search instead of the release rules",
    )
    args = parser.parse_args()
    cases = study_cases if args.study else release_cases
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        out = None
        for rows in pool.map(
            lambda case: run(args.cli, args.iterations, case), cases()
        ):
            if out is None:
                out = csv.DictWriter(
                    sys.stdout, fieldnames=rows[0], lineterminator="\n"
                )
                out.writeheader()
            if not args.study:
                for r in rows:
                    n = 4 if r["policy"] == "multi_11" else int(r["policy"][-1])
                    if r["targets"] < n or r["seconds"] < (
                        9 if r["spec"] in MAGES else 11
                    ):
                        assert r["delta"] == 0 and r["delta_half95"] == 0, r
                    if r["spec"] in MAGES:
                        assert r["flamestrike_after"] <= 1, r
            out.writerows(rows)
            sys.stdout.flush()


if __name__ == "__main__":
    main()
