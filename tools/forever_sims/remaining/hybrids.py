"""Paladin/Shaman paired scenarios from the repository root, no network required.

Use python3 -B tools/forever_sims/remaining/hybrids.py > hybrids.csv.
The WoWSims APL models the class rules; native queue tests cover their Lua translation.
All rows use explicit fixed durations. Only the Protection boss strikes the player.
"""

import argparse
import copy
import csv
import json
import math
import statistics
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

N = 1024
POLICIES = {
    "shaman_elemental": ("nova_reserve", "chain_reserve"),
    "shaman_enhancement": ("instant_bolt",),
    "paladin_retribution": ("echo_reserve", "echo_three"),
    "paladin_retribution_sof": ("echo_three",),
    "paladin_holy_shock": ("favor_shock",),
    "paladin_protection": ("shield_first",),
}


def compare(lhs, op, rhs):
    return {"cmp": {"op": "Op" + op, "lhs": {lhs: {}}, "rhs": {"const": {"val": rhs}}}}


def guard(row, *choices):
    action = row["action"]
    action["condition"] = {
        "and": {"vals": [action["condition"], {"or": {"vals": choices}}]}
    }


def change(r, policy, targets):
    rows = r["priorityList"]
    if policy == "instant_bolt":
        group = r["groups"][1]
        assert group["name"] == "AOE Rotation"
        bolt = group["actions"][-1]
        assert bolt["action"]["castSpell"]["spellId"]["spellId"] == 15208
        if targets in (2, 3):
            group["actions"].insert(0, group["actions"].pop())
    elif policy == "nova_reserve":
        assert rows[11]["action"]["castSpell"]["spellId"]["spellId"] == 408345
        if targets in (2, 3):
            guard(
                rows[11],
                compare("currentManaPercent", "Ge", "60%"),
                compare("remainingTime", "Le", "30s"),
                {
                    "auraIsActive": {
                        "auraId": {"spellId": 16246},
                        "includeReactionTime": True,
                    }
                },
            )
    elif policy == "chain_reserve":
        assert rows[10]["action"]["castSpell"]["spellId"]["spellId"] == 10605
        guard(rows[10], compare("currentManaPercent", "Ge", "40%"))
    elif policy == "echo_reserve":
        assert rows[8]["action"]["castSpell"]["spellId"]["spellId"] == 20920
        if targets not in (2, 3):
            return
        guard(
            rows[8],
            compare("currentManaPercent", "Ge", "50%"),
            compare("remainingTime", "Le", "30s"),
            {"auraIsInactive": {"auraId": {"spellId": 20293}}},
            {
                "cmp": {
                    "op": "OpGe",
                    "lhs": {
                        "auraNumStacks": {
                            "auraId": {"spellId": 1311704},
                            "includeReactionTime": True,
                        }
                    },
                    "rhs": {"const": {"val": "3"}},
                }
            },
        )
    elif policy == "echo_three":
        for v in r["valueVariables"]:
            if v["name"].startswith("Max Seal of "):
                v["value"]["const"]["val"] = "3"
    elif policy == "shield_first":
        assert rows[7]["action"]["castSpell"]["spellId"]["spellId"] == 1239570
        rows.insert(5, rows.pop(7))
    elif policy == "favor_shock":
        assert [x["action"]["castSpell"]["spellId"]["spellId"] for x in rows[7:9]] == [
            20216,
            25902,
        ]
        rows[6:9] = [rows[7], rows[8], rows[6]]
    else:
        raise ValueError(policy)


def request(spec, n, sec, seed):
    data = json.loads(Path(f"tests/Forever/wowsims/{spec}.json").read_text())
    data["simOptions"] = {
        "iterations": N,
        "randomSeed": str(seed),
        "saveAllValues": True,
    }
    data["encounter"]["duration"] = sec
    (boss,) = data["encounter"]["targets"]
    for _ in range(1, n):
        add = dict(boss)
        if spec == "paladin_protection":
            add.update(swingSpeed=0, minBaseDamage=0, parryHaste=False)
        data["encounter"]["targets"].append(add)
    p = data["raid"]["parties"][0]["players"][0]
    r = p["rotation"]
    if spec == "shaman_elemental":
        # The two in-game lines both cast the learned rank. No downranking at 20%.
        assert (
            r["priorityList"][13]["action"]["castSpell"]["spellId"]["spellId"] == 10392
        )
        r["priorityList"].pop(13)
    if spec == "shaman_enhancement":
        # The addon uses the equipped main hand. No Manual Crowd Pummeler swap.
        p["enableItemSwap"] = False
        p.pop("itemSwap")
        r["prepullActions"] = [
            v for v in r["prepullActions"] if "itemSwap" not in v["action"]
        ]
        assert "itemSwap" in r["priorityList"].pop(8)["action"]
    return data


def metrics(res, sec, tank):
    assert not res["error"] and res["iterationsDone"] == N, res.get("error")
    assert abs(res["avgIterationDuration"] - sec) < 1e-5
    p = res["raidMetrics"]["parties"][0]["players"][0]
    metric, key = ("threat", "threat") if tank else ("dps", "damage")
    main = (
        sum(t[key] for a in p["actions"] for t in a["targets"] if t["unitIndex"] == 0)
        / N
        / sec
    )
    values = p[metric]["allValues"]
    assert len(values) == N
    stats = {
        "total": p[metric]["avg"],
        "primary": main,
        "oom_s": p["secondsOomAvg"],
        "dtps": p["dtps"]["avg"],
    }
    return stats, values


def run(case):
    cli, spec, targets, sec, seed = case
    control = request(spec, targets, sec, seed)
    policies = POLICIES[spec]
    series = [control]
    for policy in policies:
        variant = copy.deepcopy(control)
        change(variant["raid"]["parties"][0]["players"][0]["rotation"], policy, targets)
        series.append(variant)
    body = "".join(json.dumps(d) + "\n" for d in series)
    raw = subprocess.run(
        [cli], input=body, stdout=subprocess.PIPE, text=True, check=True
    )
    tank = spec == "paladin_protection"
    results = [metrics(json.loads(line), sec, tank) for line in raw.stdout.splitlines()]
    assert len(results) == len(series)
    base, x = results[0]
    rows = []
    for policy, (new, y) in zip(policies, results[1:]):
        if policy in (
            "nova_reserve",
            "instant_bolt",
            "echo_reserve",
        ) and targets not in (2, 3):
            assert x == y
        if policy in ("echo_reserve", "nova_reserve") and sec <= 30:
            assert x == y
        row = {
            "spec": spec,
            "policy": policy,
            "targets": targets,
            "seconds": sec,
            "seed": seed,
            "pairs": N,
            "metric": "TPS" if tank else "DPS",
        }
        for k, v in base.items():
            row[k + "_before"] = v
            row[k + "_after"] = new[k]
            if k in ("total", "primary"):
                row[k + "_pct"] = 100 * (new[k] / v - 1)
        diff = [b - a for a, b in zip(x, y)]
        row["delta"] = statistics.mean(diff)
        row["delta_half95"] = 1.96 * statistics.stdev(diff) / math.sqrt(N)
        rows.append(
            {k: round(v, 4) if isinstance(v, float) else v for k, v in row.items()}
        )
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", default="build/Resim/cli")
    parser.add_argument("--jobs", default=2, type=int)
    args = parser.parse_args()
    cases = []
    for spec in POLICIES:
        for n in (1, 2, 3, 5) if spec.startswith("shaman_") else (1, 3):
            for sec in (
                (30, 60, 90, 120, 180)
                if spec in ("shaman_elemental", "paladin_retribution")
                else (30, 90, 180)
            ):
                cases.append((args.cli, spec, n, sec, 70110031 + len(cases) * 2000))
    # Keep the original seed assignments when extending Ret to two and five targets.
    for n in (2, 5):
        for sec in (30, 60, 90, 120, 180):
            cases.append(
                (args.cli, "paladin_retribution", n, sec, 70110031 + len(cases) * 2000)
            )
    with ThreadPoolExecutor(args.jobs) as pool:
        writer = None
        for rows in pool.map(run, cases):
            if writer is None:
                writer = csv.DictWriter(
                    sys.stdout, fieldnames=rows[0], lineterminator="\n"
                )
                writer.writeheader()
            writer.writerows(rows)
            sys.stdout.flush()


if __name__ == "__main__":
    main()
