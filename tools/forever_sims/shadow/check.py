"""Reproduce the Shadow tables from recorded per-iteration damage, without running Go."""
import csv
import gzip
import json
import math
import statistics

from run import OUT, PHASES, cases


def verify(phase, n, seed):
    with (OUT / f"{phase}.csv").open() as table, gzip.open(OUT / f"{phase}.jsonl.gz", "rt") as raw:
        rows = csv.DictReader(table)
        total = 0
        for case, row, line in zip(cases(phase), rows, raw, strict=True):
            targets, sec, name, options = case
            result = json.loads(line)
            assert (targets, sec, name, options, n, seed) == tuple(
                result[key] for key in ("targets", "sec", "name", "options", "n", "seed")
            )
            assert (targets, sec, name, n, seed) == (
                int(row["targets"]), int(row["sec"]), row["strategy"], int(row["n"]), int(row["seed"])
            )
            sample = result["values"]
            assert len(sample) == n and min(sample) > 0 and all(map(math.isfinite, sample))
            if name == "base" or phase == "inventory" and not name.endswith("-save"):
                base = sample
            diff = [x - y for x, y in zip(sample, base)]
            assert math.isclose(result["dps"], statistics.mean(sample), abs_tol=1e-5)
            for key, value in (("dps", result["dps"]), ("oom", result["oom"]),
                               ("delta", statistics.mean(diff)),
                               ("half95", 1.96 * statistics.stdev(diff) / math.sqrt(n))):
                assert float(row[key]) == round(value, 5), (case, key)
            for key, item in zip(("blast", "mana", "rune", "shield", "pain", "flay", "purge", "dynamite"),
                                 (250937, 13444, 20520, 10901, 10894, 18807, 250954, 260814)):
                assert float(row[key]) == result["uses"].get(str(item), 0)
            total += n
    print(phase, total // n, total)


if __name__ == "__main__":
    for phase, settings in PHASES.items():
        verify(phase, *settings)
