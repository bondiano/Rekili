"""Reproduce the Rogue and Warrior comparisons from the Rekili repository root.

The controls are the original WoWSims profiles. Each candidate changes one
priority rule. Run 'python3 -B tools/forever_sims/remaining/melee.py > melee.csv'.
A policy in the CSV is an experiment, not necessarily a shipped change.
"""

import argparse
import concurrent.futures
import csv
import json
import math
import statistics
import subprocess
import sys
from pathlib import Path

N = 1024
FIXTURES = Path("tests/Forever/wowsims")
WARRIORS = ("warrior_arms", "warrior_fury_2h", "warrior_fury", "warrior_protection")
ROGUES = ("rogue_assassination", "rogue_combat", "rogue_subtlety")
SHANK, CLEAVE, RUPTURE, DEATH_MARK, GHOSTLY, WHIRLWIND = (
    1329549,
    20569,
    11275,
    1325758,
    14278,
    1680,
)


def compare(field, op, value):
    return {
        "cmp": {
            "lhs": {field: {}},
            "op": "Op" + op,
            "rhs": {"const": {"val": str(value)}},
        }
    }


def spell(row):
    return row["action"].get("castSpell", {}).get("spellId", {}).get("spellId")


def request(spec, n, sec, seed, policy):
    path = FIXTURES / (spec.removesuffix("_no_slice") + ".json")
    data = json.loads(path.read_text())
    data["simOptions"] = {
        "iterations": N,
        "randomSeed": str(seed),
        "debug": False,
        "saveAllValues": True,
    }
    encounter = data["encounter"]
    encounter["duration"] = sec
    (boss,) = encounter["targets"]
    for _ in range(n - 1):
        encounter["targets"].append(
            dict(boss, swingSpeed=0, minBaseDamage=0, parryHaste=False)
        )
    player = data["raid"]["parties"][0]["players"][0]
    rotation = player["rotation"]
    rows = rotation["priorityList"]
    variables = {var["name"]: var["value"] for var in rotation["valueVariables"]}
    if spec.endswith("_no_slice"):
        # The second Subtlety build documented by tests/Forever/wowsims_rogue_spec.lua.
        player["talentsString"] = "005320012-320002-025210231321101151"
        variables["Use Slice and Dice"]["const"]["val"] = "false"
    if policy == "base":
        return data
    if policy == "cleave50_3plus":
        (cleave,) = [r["action"] for r in rows if spell(r) == CLEAVE]
        # Retain the original rage floor and the original action position.
        cleave["condition"]["and"]["vals"].append(
            {
                "or": {
                    "vals": [
                        compare("numberTargets", "Lt", 3),
                        compare("currentRage", "Ge", 50),
                    ]
                }
            }
        )
    elif policy == "shank_low":
        assert spell(rows[9]) == SHANK
        vals = [rows[9]["action"]["condition"], compare("currentEnergy", "Lt", 35)]
        if spec == "rogue_subtlety":
            vals.append(
                {"not": {"val": {"spellIsReady": {"spellId": {"spellId": GHOSTLY}}}}}
            )
        rows[9]["action"]["condition"] = {"and": {"vals": vals}}
    elif policy in ("rupture_first_3", "rupture_first_4"):
        assert [spell(r) for r in rows[18:20]] == [DEATH_MARK, RUPTURE]
        if policy.endswith("_3"):
            rows[19]["action"]["condition"]["and"]["vals"][1] = compare(
                "currentComboPoints", "Ge", 3
            )
        rows[18], rows[19] = rows[19], rows[18]
    else:
        raise ValueError(policy)
    return data


def metrics(result, spec, sec):
    assert not result["error"], result["error"]
    assert result["iterationsDone"] == N
    assert abs(result["avgIterationDuration"] - sec) < 1e-5
    p = result["raidMetrics"]["parties"][0]["players"][0]
    tank = spec == "warrior_protection"
    warrior = spec.startswith("warrior_")
    metric, key = ("threat", "threat") if tank else ("dps", "damage")
    main = sum(
        t[key] for a in p["actions"] for t in a["targets"] if t["unitIndex"] == 0
    )
    resource = "ResourceTypeRage" if warrior else "ResourceTypeEnergy"
    spent = -sum(
        min(0, r["actualGain"]) for r in p["resources"] if r["type"] == resource
    )
    # Count casts on the current target only. Cleave and Whirlwind also hit nearby enemies.
    values = {"total": p[metric]["avg"], "primary": main / sec / N, "spent": spent / N}
    for name, action in (
        ("cleave", CLEAVE),
        ("whirlwind", WHIRLWIND),
        ("shank", SHANK),
        ("rupture", RUPTURE),
        ("death_mark", DEATH_MARK),
    ):
        values[name] = (
            sum(
                t["casts"]
                for a in p["actions"]
                if a["id"].get("spellId") == action
                for t in a["targets"]
                if t["unitIndex"] == 0
            )
            / N
        )
    return values, p[metric]["allValues"]


def run(cli, case):
    spec, n, sec, seed, policies = case
    packets = [request(spec, n, sec, seed, policy) for policy in ("base", *policies)]
    body = "".join(json.dumps(q) + "\n" for q in packets)
    result = subprocess.run(
        [cli], input=body, stdout=subprocess.PIPE, text=True, check=True
    )
    runs = [metrics(json.loads(line), spec, sec) for line in result.stdout.splitlines()]
    assert len(runs) == len(packets)
    old, x = runs[0]
    output = []
    for policy, (new, y) in zip(policies, runs[1:]):
        assert len(x) == len(y) == N
        diff = [b - a for a, b in zip(x, y)]
        if policy == "cleave50_3plus" and n < 3:
            assert not any(diff) and old == new
        row = {
            "spec": spec,
            "targets": n,
            "seconds": sec,
            "policy": policy,
            "seed": seed,
            "pairs": N,
            "metric": "TPS" if spec == "warrior_protection" else "DPS",
        }
        for key in old:
            row[key + "_before"] = old[key]
            row[key + "_after"] = new[key]
            if key in ("total", "primary"):
                row[key + "_pct"] = 100 * (new[key] / old[key] - 1)
        row["delta"] = statistics.mean(diff)
        row["delta_half95"] = 1.96 * statistics.stdev(diff) / math.sqrt(N)
        output.append(
            {k: round(v, 4) if isinstance(v, float) else v for k, v in row.items()}
        )
    return output


def cases():
    seed = 30501234
    for spec in (*WARRIORS, *ROGUES, "rogue_subtlety_no_slice"):
        warrior = spec in WARRIORS
        for n in (1, 2, 3, 5) if warrior else (1,):
            for sec in (15, 45, 90, 180):
                if warrior:
                    policies = ["cleave50_3plus"]
                else:
                    policies = ["shank_low"] if spec in ROGUES else []
                    if spec.startswith("rogue_subtlety"):
                        policies += ["rupture_first_3", "rupture_first_4"]
                yield spec, n, sec, seed, policies
                seed += 2000


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", default="build/Resim/cli")
    args = parser.parse_args()
    writer = None
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        for rows in pool.map(lambda case: run(args.cli, case), cases()):
            if writer is None:
                writer = csv.DictWriter(
                    sys.stdout, fieldnames=rows[0], lineterminator="\n"
                )
                writer.writeheader()
            writer.writerows(rows)
            sys.stdout.flush()


if __name__ == "__main__":
    main()
