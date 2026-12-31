"""Paired experiments with the normal WoWSims Forever JSON lines driver.

Run from the root with python3 -B tools/forever_sims/remaining/dots.py > dots.csv.
One stationary level-60 loadout per pack. All targets live the full encounter.
"""

import argparse
import csv
import json
import math
import statistics
import subprocess
import sys
from pathlib import Path

SPECS = (
    "warlock_affliction",
    "warlock_demonology",
    "warlock_destruction",
    "warlock_shadow_brand",
    "warlock_sm_ruin",
    "druid_balance",
    "druid_feral",
)
DURATIONS = (12, 30, 45, 60, 90, 120, 180)
ROOT = Path("tests/Forever/wowsims")


def above(s):
    return {
        "cmp": {
            "op": "OpGt",
            "lhs": {"remainingTime": {}},
            "rhs": {"const": {"val": f"{s}s"}},
        }
    }


def request(spec, n, sec, iterations, seed, variant):
    data = json.loads((ROOT / (spec + ".json")).read_text())
    data["simOptions"] = {
        "iterations": iterations,
        "randomSeed": str(seed),
        "saveAllValues": True,
    }
    data["encounter"]["duration"] = sec
    data["encounter"]["targets"] *= n
    p = data["raid"]["parties"][0]["players"][0]
    rot = p["rotation"]
    rows = rot["priorityList"]
    if spec == "warlock_sm_ruin":
        # The Rekili recipe omits the unsupported DPET-based Agony swap and
        # refreshes the other three dots at cast time. The upstream JSON does not.
        assert [
            x["action"]["strictMultidot"]["spellId"]["spellId"] for x in rows[7:10]
        ] == [11672, 18881, 11668]
        assert n == 1
        for row in rows[7:10]:
            row["action"].pop("condition")
        del rows[5:7]
    if spec == "druid_balance":
        # The live pack spends Eclipse immediately, without WoWSims reaction time.
        for var in rot["valueVariables"]:
            if var["name"] == "eclipse_handler":
                var["value"] = json.loads(
                    json.dumps(var["value"]).replace(
                        '"includeReactionTime": true', '"includeReactionTime": false'
                    )
                )
    if variant != "before":
        modify(spec, rot, variant)
    return data


def simulate(cli, requests):
    batch = "".join(json.dumps(x) + "\n" for x in requests)
    output = subprocess.run(
        [cli], input=batch, text=True, stdout=subprocess.PIPE, check=True
    )
    results = [json.loads(line) for line in output.stdout.splitlines()]
    assert len(results) == len(requests)
    samples = []
    for req, result in zip(requests, results):
        assert not result.get("error"), result["error"]
        assert result["iterationsDone"] == req["simOptions"]["iterations"]
        assert abs(result["avgIterationDuration"] - req["encounter"]["duration"]) < 1e-5
        p = result["raidMetrics"]["parties"][0]["players"][0]
        values = p["dps"]["allValues"]
        assert len(values) == result["iterationsDone"]
        main = sum(
            t["damage"]
            for a in p["actions"]
            for t in a["targets"]
            if t["unitIndex"] == 0
        )
        samples.append(
            (
                values,
                main / len(values) / result["avgIterationDuration"],
                p["secondsOomAvg"],
            )
        )
    return samples


def cases():
    for index, spec in enumerate(SPECS):
        for targets in (1, 2, 3, 4, 5) if spec == "druid_balance" else (1,):
            for sec in DURATIONS:
                yield (
                    spec,
                    targets,
                    sec,
                    30300000 + 100000 * index + 10000 * targets + sec * 17,
                )


def modify(spec, rot, variant):
    rows = rot["priorityList"]
    if spec == "warlock_sm_ruin":
        for row, seconds in zip(rows[5:8], variant):
            row["action"]["condition"] = above(seconds)
    elif spec == "warlock_affliction":
        if variant[0] == "tick":
            tests = rows[10]["action"]["channelSpell"]["interruptIf"]["or"]["vals"]
            for rule in tests:
                rule["and"]["vals"][0]["cmp"]["rhs"]["const"]["val"] = str(variant[1])
        else:
            group = next(
                g for g in rot["groups"] if g["name"] == "Single Target DoT Logic"
            )
            for row, seconds in zip(group["actions"], variant):
                a = row["action"]
                a["condition"] = {"and": {"vals": [a["condition"], above(seconds)]}}
    elif spec.startswith("warlock_"):
        group = next(g for g in rot["groups"] if g["name"] == "Single Target DoT Logic")
        for row in group["actions"]:
            action = row["action"]
            spell = action["castSpell"]["spellId"]["spellId"]
            if spell in variant:
                gate = action["condition"]["and"]["vals"][-1]["cmp"]
                assert "dotBaseDuration" in gate["rhs"]
                gate["rhs"] = {"const": {"val": str(variant[spell]) + "s"}}
    elif spec == "druid_balance":
        if variant[0] == "finish":
            rows[6]["action"]["condition"]["or"]["vals"].append(
                {
                    "and": {
                        "vals": [
                            {
                                "cmp": {
                                    "op": "OpEq",
                                    "lhs": {"numberTargets": {}},
                                    "rhs": {"const": {"val": "4"}},
                                }
                            },
                            {"not": {"val": above(variant[1])}},
                        ]
                    }
                }
            )
        elif variant[0] == "hurricane":
            rows[6]["action"]["condition"]["or"]["vals"][0]["cmp"]["rhs"]["const"][
                "val"
            ] = str(variant[1])
        elif variant[0] == "eclipse":
            rows.insert(8, rows.pop(10))
        else:
            for index, seconds in enumerate(variant, 8):
                rows[index]["action"]["condition"] = above(seconds)
    elif spec == "druid_feral":
        values = {
            v["name"]: v["value"]["const"]
            for v in rot["valueVariables"]
            if "const" in v["value"]
        }
        for key, value in zip(["Fight-end Bite CP", "Rip minimum fight left"], variant):
            values[key]["val"] = str(value)
    else:
        raise ValueError(spec)


def holdout():
    # Additional encounters use a separate seed series, including times near the cutoffs.
    for index, (spec, targets) in enumerate(
        [("druid_balance", 4), ("warlock_sm_ruin", 1), ("warlock_demonology", 1)]
    ):
        for sec in (6, 8, 10, 14, 15, 16, 18, 22, 25, 37, 75, 135):
            yield spec, targets, sec, 70100000 + 100000 * index + sec * 2000


def variants(spec):
    return {
        "warlock_affliction": [("wrack_1", ("tick", 1)), ("wrack_3", ("tick", 3))],
        "warlock_demonology": [("immolate_8", {11668: 8})],
        "warlock_destruction": [("corruption_12", {11672: 12})],
        "warlock_shadow_brand": [("agony_16", {11713: 16})],
        "warlock_sm_ruin": [
            ("dots_9_16_9", (9, 16, 9)),
            ("dots_10_22_12", (10, 22, 12)),
        ],
        "druid_balance": [("hurricane_final_12", ("finish", 12))],
        "druid_feral": [("bite_4", (4, "8s"))],
    }[spec]


def comparisons(cli, saved=None, extra=False):
    for spec, n, sec, seed in holdout() if extra else cases():
        changes = variants(spec)
        if extra and spec == "warlock_sm_ruin":
            changes = changes[1:]
        if not extra and spec == "druid_balance" and n in (3, 4):
            changes.append(("hurricane_3", ("hurricane", 3)))
        requests = [request(spec, n, sec, 1024, seed, v) for _, v in changes]
        if saved:
            control = json.loads((saved / f"before-{seed}.json").read_text())
            results = simulate(cli, requests)
        else:
            control, *results = simulate(
                cli, [request(spec, n, sec, 1024, seed, "before"), *requests]
            )
        x, primary, oom = control
        for (label, _), (y, new_primary, new_oom) in zip(changes, results):
            assert len(x) == len(y) == 1024
            if label == "hurricane_final_12" and n != 4:
                assert x == y
            change = [b - a for a, b in zip(x, y)]
            mean = statistics.mean
            row = {
                "spec": spec,
                "policy": label,
                "targets": n,
                "seconds": sec,
                "seed": seed,
                "pairs": len(x),
                "before": mean(x),
                "after": mean(y),
                "pct": 100 * mean(change) / mean(x),
                "delta": mean(change),
                "half95": 1.96 * statistics.stdev(change) / math.sqrt(len(change)),
                "primary_before": primary,
                "primary_after": new_primary,
                "oom_before": oom,
                "oom_after": new_oom,
            }
            yield {
                k: round(v, 5) if isinstance(v, float) else v for k, v in row.items()
            }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", default="build/Resim/cli")
    parser.add_argument(
        "--saved", type=Path, help="previously captured before-<seed>.json samples"
    )
    parser.add_argument(
        "--holdout", action="store_true", help="run an additional set of durations"
    )
    args = parser.parse_args()
    writer = None
    for result in comparisons(args.cli, args.saved, args.holdout):
        if not writer:
            writer = csv.DictWriter(sys.stdout, fieldnames=result, lineterminator="\n")
            writer.writeheader()
        writer.writerow(result)
        sys.stdout.flush()
