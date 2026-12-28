"""Run independent batches or verify the stored WoWSims results."""

import argparse
import csv
import gzip
import json
import math
import os
import subprocess
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from statistics import mean, stdev
from time import monotonic

from build import OUT
from inputs import kits, request, rotations

durations = [45, 60, 75, 90, 120, 150, 180, 240, 270, 300, 330, 360, 420]
timings = ["current", "none", "pot", "rune", "early", "normal", "emergency", "mender1", "mender15"]
ids = {5188:"touch4", 9889:"touch10", 9841:"rejuvenation", 9858:"regrowth9", 8941:"regrowth5",
       1238215:"growth", 18562:"swiftmend", 1328621:"bloom", 29166:"innervate",
       13444:"pot", 20520:"rune", 250949:"mender"}


def jobs(stage):
    if stage == "bounds":
        for profile in ["tank", "raid"]:
            for inn in [False, True]:
                for sec in [45, 50, 55, 60, 75]:
                    for timing in ["current", "current_solo", "mender1", "mender1_solo"]:
                        yield profile, sec, "owl", timing, inn
                for sec in [100, 110, 115, 120, 130, 140, 150, 160, 180, 240, 360, 420]:
                    for timing in ["current", "early"]:
                        yield profile, sec, "owl", timing, inn
        return
    for profile in rotations:
        for sec in durations:
            if stage == "screen":
                for kit in kits:
                    yield profile, sec, kit, "current", True
                for timing in timings[1:]:
                    yield profile, sec, "base", timing, True
            else:
                for innervate in [True, False]:
                    yield profile, sec, "base", "current", innervate
                    for timing in ["current", "early", "normal", "mender1", "mender15", "none"]:
                        yield profile, sec, "owl", timing, innervate


def metrics(req, result, job):
    profile, sec, kit, timing, innervate = job
    assert not result.get("error"), (job, result["error"])
    p = result["raidMetrics"]["parties"][0]["players"][0]
    h = p["hps"]
    n = req["simOptions"]["iterations"]
    assert int(h["aggregatorData"]["n"]) == len(h["allValues"]) == n
    assert p["name"] == profile and h["min"] > 0 and not p["chanceOfDeath"], job
    casts, healing = defaultdict(float), defaultdict(float)
    for a in p["actions"]:
        key = a["id"].get("itemId", a["id"].get("spellId"))
        for t in a["targets"]:
            if not a["id"]["tag"]:
                casts[key] += t["casts"]/n
            healing[key] += t["healing"]/n/sec
    assert math.isclose(sum(healing.values()), h["avg"], rel_tol=1e-8), (job, healing, h["avg"])
    assert all(healing[key] > 0 for key in rotations[profile]+[1328621]), (job, healing)
    if timing.startswith("mender"):
        assert casts[250949] == 1 and (sec > 120 or casts[13444] == 0), job
    if timing in ("none", "rune"):
        assert not casts[13444], job
    if timing in ("none", "pot") or timing.endswith("_solo"):
        assert not casts[20520], job
    if not innervate:
        assert not casts[29166], job
    row = dict(profile=profile, seconds=sec, kit=kit, timing=timing, self_innervate=int(innervate),
               iterations=n, seed=req["simOptions"]["randomSeed"], raw_hps=h["avg"],
               ci95_half=1.96*stdev(h["allValues"])/math.sqrt(n), oom_s=p["secondsOomAvg"])
    for key, name in ids.items():
        row[name] = casts[key]
        if key < 10000 or key in (1238215, 18562, 1328621):
            row[name+"_hps"] = healing[key]
    return row, h["allValues"]


def run(stage, check, worker_count):
    n, seed = (64, 28122026) if stage == "screen" else (256, 70574989)
    if stage == "bounds":
        n, seed = 384, 45060123
    tasks = list(jobs(stage))
    raw = OUT / stage
    raw.mkdir(exist_ok=True)
    start = monotonic()

    def worker(batch):
        with ExitStack() as stack:
            cli = None
            rows = []
            for job in batch:
                req = request(*job[:4], n, seed, job[4])
                path = raw / ("-".join(map(str, job))+".json.gz")
                if check:
                    with gzip.open(path) as f:
                        stored = json.load(f)
                    assert req == stored["request"]
                    result = stored["result"]
                else:
                    if cli is None:
                        cli = stack.enter_context(subprocess.Popen([OUT/"cli"], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, env=dict(os.environ, GOMAXPROCS="1")))
                    encoded = json.dumps(req, separators=(",",":")).encode()
                    cli.stdin.write(encoded+b"\n")
                    cli.stdin.flush()
                    response = cli.stdout.readline()
                    result = json.loads(response)
                    with gzip.open(path,"wb",compresslevel=2) as f:
                        f.write(b'{"request":'+encoded+b',"result":'+response+b'}')
                rows.append((job, metrics(req, result, job)))
            return rows

    with ThreadPoolExecutor(worker_count) as pool:
        data = dict(pair for pairs in pool.map(worker, [tasks[i::worker_count] for i in range(worker_count)]) for pair in pairs)
    with (OUT / (stage+".csv")).open("w") as f:
        writer = None
        for job in tasks:
            row, values = data[job]
            profile, sec, kit, timing, inn = job
            controls = ["owl"] if stage == "bounds" else ["base", "owl"]
            for control in controls:
                reference = "current_solo" if timing.endswith("_solo") else "current"
                ref = data[(profile, sec, control, reference, inn)][1]
                diff = [x-y for x, y in zip(values, ref)]
                row["vs_"+control] = mean(diff)
                row["vs_"+control+"_ci95_half"] = 1.96*stdev(diff)/math.sqrt(n)
            if not writer:
                writer = csv.DictWriter(f, fieldnames=row)
                writer.writeheader()
            writer.writerow({k: round(v, 6) if isinstance(v,float) else v for k,v in row.items()})
    print(stage, len(data), "requests,", n*len(data), "iterations,", round(monotonic()-start,1), "s")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=("screen", "confirm", "bounds"))
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--workers", type=int, default=2)
    args = parser.parse_args()
    run(args.stage, args.check, args.workers)
