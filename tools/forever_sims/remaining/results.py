"""Combine the results of the four paired WoWSims drivers.

Pass a directory containing ranged.csv, study.csv, melee.csv, hybrids.csv,
dots.csv and holdout.csv. The output distinguishes shipped rules from tests.
"""

import argparse
import csv
import sys
from pathlib import Path

SOURCES = ("ranged", "study", "melee", "hybrids", "dots", "holdout")
RULES = {
    "warrior_arms": "cleave50_3plus",
    "warrior_fury_2h": "cleave50_3plus",
    "rogue_subtlety_no_slice": "rupture_first_4",
    "shaman_elemental": "nova_reserve",
    "shaman_enhancement": "instant_bolt",
    "paladin_retribution": "echo_reserve",
    "warlock_sm_ruin": "dots_10_22_12",
    "warlock_demonology": "immolate_8",
    "druid_balance": "hurricane_final_12",
}


def combine(root):
    for source in SOURCES:
        with (root / f"{source}.csv").open(newline="") as src:
            for entry in csv.DictReader(src):
                spec, policy = entry["spec"], entry["policy"]
                shipped = source == "ranged" or RULES.get(spec) == policy
                row = {
                    "status": "shipped" if shipped else "experiment",
                    "source": source,
                    "spec": spec,
                    "policy": policy,
                    "targets": entry["targets"],
                    "seconds": entry["seconds"],
                    "seed": entry["seed"],
                    "pairs": entry["pairs"],
                    "metric": entry.get("metric", "DPS"),
                    "yards": entry.get("yards", ""),
                }
                for version in ("before", "after"):
                    total = entry.get(f"total_{version}") or entry[version]
                    # Some drivers also produce an actor-only subtotal. With a
                    # single enemy the player's pets hit that same target.
                    main = (
                        total if row["targets"] == "1" else entry[f"primary_{version}"]
                    )
                    row[f"total_{version}"] = total
                    row[f"primary_{version}"] = main
                    row[f"oom_s_{version}"] = entry.get(
                        f"oom_s_{version}", entry.get(f"oom_{version}", "")
                    )
                row["total_pct"] = entry.get("total_pct") or entry["pct"]
                row["primary_pct"] = round(
                    (float(row["primary_after"]) / float(row["primary_before"]) - 1)
                    * 100,
                    4,
                )
                row["delta"] = entry["delta"]
                row["delta_half95"] = entry.get("delta_half95") or entry["half95"]
                yield row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    opt = parser.parse_args()
    rows = sorted(
        combine(opt.directory),
        key=lambda r: (
            r["status"] != "shipped",
            r["spec"],
            int(r["targets"]),
            int(r["seconds"]),
            r["policy"],
        ),
    )
    final = [r for r in rows if r["status"] == "shipped"]
    assert len({(r["spec"], r["targets"], r["seconds"]) for r in final}) == len(final)
    assert all(int(r["pairs"]) == 1024 for r in rows)
    writer = csv.DictWriter(sys.stdout, fieldnames=rows[0], lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)


if __name__ == "__main__":
    main()
