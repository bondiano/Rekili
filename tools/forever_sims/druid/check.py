"""Recompute the CSVs from stored requests and verify the recommendation comparisons."""

import csv
import json

from build import OUT
from inputs import request
from simulate import jobs, run


def table(stage):
    before = (OUT / f"{stage}.csv").read_bytes()
    run(stage, check=True, worker_count=2)
    assert before == (OUT / f"{stage}.csv").read_bytes(), stage
    with (OUT / f"{stage}.csv").open() as f:
        rows = list(csv.DictReader(f))
    unique = {json.dumps(request(*job[:4], 1, 1, job[4]), sort_keys=True) for job in jobs(stage)}
    print(stage, len(unique), "distinct requests,", len(unique)*int(rows[0]["iterations"]), "trials")
    return {(r["profile"], int(r["seconds"]), r["kit"], r["timing"], int(r["self_innervate"])): r
            for r in rows}


def above(row, control):
    return float(row["vs_"+control]) > float(row["vs_"+control+"_ci95_half"])


if __name__ == "__main__":
    screen = table("screen")
    confirm = table("confirm")
    bounds = table("bounds")
    for data, count in [(screen, 39), (confirm, 78)]:
        owl = [v for k, v in data.items() if k[2:4] == ("owl", "current")]
        assert len(owl) == count and all(above(r,"base") for r in owl)
    for (profile, sec, kit, timing, inn), row in screen.items():
        if kit in ("whale", "sages"):
            assert row["raw_hps"] == screen[profile, sec, "owl", timing, inn]["raw_hps"]
        if kit == "no_cleric":
            assert float(row["vs_base"]) < 0
    for profile in ("tank", "raid"):
        for sec in (45, 50, 55, 60):
            for timing in ("mender1", "mender1_solo"):
                assert above(bounds[profile, sec, "owl", timing, 1], "owl")
        for inn in (0, 1):
            for data in (confirm, bounds):
                assert above(data[profile, 150, "owl", "early", inn], "owl")
    assert float(bounds["tank", 45, "owl", "mender1_solo", 0]["vs_owl"]) < 0
    assert float(bounds["tank", 75, "owl", "mender1_solo", 1]["vs_owl"]) < 0
    print("All checks passed")
