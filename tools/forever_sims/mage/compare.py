"""Summarize paired alternatives using per-iteration differences."""
import gzip
import json
from math import sqrt
from statistics import mean, stdev
import sys
from model import OUT


def rows(phase, left, right, targets=None):
    for path in sorted((OUT/phase).glob("*.json.gz")):
        key, mode, sec, count, seed = path.name.split(".")[0].split("-")
        if targets and targets != int(count):
            continue
        data = json.loads(gzip.decompress(path.read_bytes()))
        if left not in data or right not in data:
            continue
        a, b = data[left], data[right]
        delta = [x-y for x, y in zip(a["values"], b["values"])]
        yield dict(key=key[7:], mode=mode, sec=int(sec), targets=int(count), seed=int(seed), n=len(delta),
                   a=a["mean"], b=b["mean"], diff=mean(delta), ci=1.96*stdev(delta)/sqrt(len(delta)),
                   pot=a["uses"].get("250937",0), mana=b["uses"].get("13444",0))


if __name__ == "__main__":
    phase, left, right, targets = sys.argv[1:]
    out = list(rows(phase, left, right, int(targets)))
    for k in sorted({(x["key"],x["mode"]) for x in out}):
        pts = sorted((x for x in out if (x["key"],x["mode"])==k), key=lambda x:x["sec"])
        print(k[0], k[1][:2], " ".join(f"{r['sec']}={r['diff']:+.0f}" + ("*" if abs(r['diff'])>r['ci'] else "") for r in pts))
