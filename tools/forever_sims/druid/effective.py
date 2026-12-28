"""Replay stored trials with an independent deficit for each heal recipient."""

import csv
import gzip
import json
import math
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from itertools import product
from statistics import mean, stdev

from build import OUT


def jobs():
    for profile, inn in product(("tank", "raid"), (True, False)):
        for sec in (45, 60, 75, 90, 120, 150, 240, 300):
            yield "confirm", profile, sec, "base", "current", inn
            for timing in ("current", "early", "normal", "mender1", "mender15"):
                yield "confirm", profile, sec, "owl", timing, inn
        for sec, timing in product((45, 60, 75), ("current_solo", "mender1_solo")):
            yield "bounds", profile, sec, "owl", timing, inn


def previous(job):
    stage, *key = job
    path = OUT / stage / ("-".join(map(str, key))+".json.gz")
    with gzip.open(path) as f:
        record = json.load(f)
    hps = record["result"]["raidMetrics"]["parties"][0]["players"][0]["hps"]
    return record["request"], hps["allValues"]


def replay(batch):
    result = {}
    with tempfile.TemporaryFile(dir=OUT) as stats, subprocess.Popen(
        [OUT/"cli"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=stats,
        env=dict(os.environ, GOMAXPROCS="1", DRUID_DAMAGE="1")
    ) as cli:
        for job in batch:
            req, original = previous(job)
            stats.seek(0)
            stats.truncate()
            cli.stdin.write(json.dumps(req).encode()+b"\n")
            cli.stdin.flush()
            response = cli.stdout.readline()
            stats.seek(0)
            samples = [list(map(float, s.split())) for s in stats]
            assert len(samples) == len(original), job
            raw = json.loads(response)["raidMetrics"]["parties"][0]["players"][0]["hps"]["allValues"]
            assert len(raw) == len(original)
            for (recorded, actual, targets), x, y in zip(samples, raw, original):
                assert math.isclose(recorded, x, rel_tol=1e-10) and math.isclose(x, y, rel_tol=1e-10), job
                assert targets == (5 if job[1] == "raid" else 1) and 0 < actual <= recorded, job
            result[job] = [s[1] for s in samples]
    return result


def summarize(tasks, data):
    rows = []
    for job in tasks:
        stage, profile, sec, kit, timing, inn = job
        req, raw = previous(job)
        vals = data[job]
        ref = data[stage, profile, sec, "owl", "current_solo" if stage=="bounds" else "current", inn]
        diff = [x-y for x, y in zip(vals, ref)]
        n = len(raw)
        assert len(vals) == n and all(0 < x <= y for x,y in zip(vals,raw))
        # The available deficit cannot exceed all incoming damage so far.
        rate, pulse = (610, 4080) if profile == "raid" else (680, 2400)
        incoming = rate + pulse*((sec+6)//12)/sec
        assert max(vals) <= incoming+1e-7
        rows.append(dict(profile=profile, seconds=sec, self_innervate=int(inn), kit=kit, timing=timing,
                         iterations=n, seed=req["simOptions"]["randomSeed"], raw_hps=mean(raw),
                         effective_hps=mean(vals), ci95_half=1.96*stdev(vals)/math.sqrt(n),
                         overheal_pct=100*(1-mean(vals)/mean(raw)), vs_owl=mean(diff),
                         vs_owl_ci95_half=1.96*stdev(diff)/math.sqrt(n)))
    return rows


if __name__ == "__main__":
    tasks = list(jobs())
    path = OUT/"effective.json.gz"
    if "--check" in sys.argv:
        with gzip.open(path) as f:
            data = {tuple(key): vals for key, vals in json.load(f)}
    else:
        with ThreadPoolExecutor(2) as pool:
            data = dict(pair for d in pool.map(replay, (tasks[::2], tasks[1::2])) for pair in d.items())
        with gzip.open(path,"wt") as f:
            json.dump([(key,data[key]) for key in tasks], f)
    rows = summarize(tasks, data)
    with (OUT/"effective.csv").open("w") as f:
        writer = csv.DictWriter(f, fieldnames=rows[0])
        writer.writeheader()
        for row in rows:
            writer.writerow({k: round(v,6) if isinstance(v,float) else v for k,v in row.items()})
    print(len(rows), "matched replays,", sum(r["iterations"] for r in rows), "trials")
