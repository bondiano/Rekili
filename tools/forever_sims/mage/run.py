"""Paired experiments. Each row has its own fresh request and full per-iteration DPS."""
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import copy
import csv
import gzip
import json
import math
import os
import statistics
import subprocess
import sys
import threading
import time

from model import OUT, player

PROFILES = json.loads((OUT / "lists.json").read_text())
APL = json.loads((OUT / "apl.json").read_text())
INPUTS = {k: json.loads((OUT / "inputs" / (k + ".json")).read_text()) for k in PROFILES}
LOCAL = threading.local()
PROCS = []


def opener(spell):
    ref = {"spellId": spell}
    return {"action": {"castSpell": {"spellId": ref}},
            "doAtValue": {"math": {"op": "OpMul", "lhs": {"spellCastTime": {"spellId": ref}},
                                   "rhs": {"const": {"val": "-1"}}}}}


def request(k, mode, sec, targets, n, seed, label, debug=False):
    data = copy.deepcopy(INPUTS[k])
    data.pop("type", None)
    data["simOptions"] = dict(iterations=n, randomSeed=seed, saveAllValues=True, debug=debug)
    enc = data["encounter"]
    enc.update(duration=sec, durationVariation=0)
    enc["targets"] *= targets
    raid = data["raid"]
    raid["buffs"] = dict(prayerOfSpirit=True, arcaneIntellect=True, markOfTheWild=True, powerWordFortitude=True,
                         moonkinAura=True, leaderOfThePack=True, trueshotAura=True)
    raid["debuffs"] = dict(curseOfElements=True, judgementOfWisdom=True, faerieFire=True, sunderArmor=True)
    p = player(data)
    p["buffs"] = dict(greaterBlessingOfKings=True, greaterBlessingOfWisdom=1, greaterBlessingOfMight=1)
    if targets > 1:
        p["distanceFromTarget"] = 8
    prep = p["rotation"]["prepullActions"]
    if mode == "frontier" and k == "jasnah_pure_arcane":
        prep = [opener(1326082)]
    if targets > 1 and mode == "standard" and k == "jasnah_arcane_pyroblast":
        prep = [opener(10216)]
    elixirs = [13454, 250337, 250341, 17708 if PROFILES[k]["spec"] == "frost" or k == "jasnah_pure_arcane" else 6373]
    style = label if label in ("burst", "mana", "early", "before") else "live"
    if label == "bare":
        elixirs = []
    elif label == "both":
        elixirs.append(6373 if 17708 in elixirs else 17708)
    elif label == "noSchool":
        elixirs.pop()
    elif label == "shipped":
        if k == "jasnah_pure_arcane" and mode == "frontier":
            elixirs[-1] = 6373
    elif label == "fireOnly":
        elixirs[-1] = 6373
    elif label == "noRegen":
        elixirs.remove(250341)
    elif label in ("sages", "whale"):
        elixirs[1] = 250338 if label == "sages" else 250348
    elif label == "elemental":
        enc["targets"][0]["mobType"] = "MobTypeElemental"
    elif label not in ("live", "before", "wisdom", "burst", "mana", "early"):
        raise ValueError(label)
    pot = 250954 if label == "elemental" else 250937
    p["consumables"] = dict(elixirIds=elixirs, flaskId=13511 if label == "wisdom" else 13512, foodId=13935,
                            mhImbueId=20750, offensivePotId=pot, resourcePotId=13444, conjuredId=20520)
    lines = [line for line in APL[k][mode+"-"+style] if
             line["action"].get("castSpell", {}).get("spellId", {}).get("itemId") != (250937 if pot == 250954 else 250954)]
    p["rotation"] = dict(type="TypeAPL", prepullActions=prep, priorityList=lines)
    return data


def simulate(d):
    if not hasattr(LOCAL, "proc"):
        LOCAL.proc = subprocess.Popen([OUT / "cli"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                      env=dict(os.environ, GOMAXPROCS="1"))
        PROCS.append(LOCAL.proc)
    proc = LOCAL.proc
    proc.stdin.write(json.dumps(d, separators=(",", ":")).encode()+b"\n")
    proc.stdin.flush()
    result = json.loads(proc.stdout.readline())
    if result.get("error"):
        raise RuntimeError(str(result["error"])[:1200])
    unit = result["raidMetrics"]["parties"][0]["players"][0]
    n = d["simOptions"]["iterations"]
    values = unit["dps"]["allValues"]
    assert len(values) == n and math.isclose(sum(values)/n, unit["dps"]["avg"]) and min(values)>0
    uses = Counter()
    for x in unit["actions"]:
        ref = x["id"]
        i = ref.get("spellId") or ref.get("itemId")
        if i and not ref.get("tag"):
            uses[str(i)] += sum(t["casts"] for t in x["targets"])/n
    if d["simOptions"]["debug"]:
        return result
    return dict(mean=unit["dps"]["avg"], values=values, oom=unit["secondsOomAvg"], uses=dict(+uses),
                consumables=player(d)["consumables"])


def close():
    for proc in PROCS:
        proc.stdin.close()
        assert proc.wait() == 0


def jobs(phase):
    for k in sorted(PROFILES):
        for mode in ("standard", "frontier"):
            if phase == "trace":
                for count in (1, 4):
                    yield k, mode, 120, count, 3, 780231, ["live"]
            elif phase == "grid":
                for sec in (45, 55, 60, 68, 75, 90, 105, 120, 135, 150, 180, 195, 210, 240, 300, 360):
                    labels = ["live", "burst", "mana", "early"]
                    if sec in (60, 150, 300):
                        labels += ["bare", "sages", "whale", "noSchool", "noRegen", "both", "wisdom", "elemental"]
                    yield k, mode, sec, 1, 64, 892451+sec, labels
                for sec in (60, 120, 180):
                    for targets in (3, 4):
                        yield k, mode, sec, targets, 64, 425738+sec, ["live", "burst", "mana", "early", "both"]
            elif phase == "confirm":
                durations = {
                    "arcane_pyroblast": [45, 50, 53, 55, 58, 60, 65, 68, 70, 75, 90],
                    "pure_arcane": [45, 50, 53, 55, 60, 68, 75, 90],
                    "fireball_arcane": [68, 75, 80, 85, 90, 95, 105, 115],
                    "frost_9_5_37": [90, 95, 100, 105, 110, 115, 120],
                    "frost_18_0_33": [90, 95, 100, 105, 110, 115, 120],
                    "frost_incineration": [120, 135, 150, 165, 180, 195, 210, 230],
                    "frost_no_wc": [120, 135, 150, 165, 180, 195, 210, 230],
                    "frostfire": [50, 55, 58, 60, 62, 65, 68, 70, 75],
                    "scorch": [70, 75, 80, 85, 90, 95, 100, 105, 110, 115],
                    "scorch_aoe": [60, 68, 75, 80, 85, 90, 95, 105, 115],
                }
                for sec in durations[k[7:]]:
                    labels = ["mana", "burst"]
                    if k == "jasnah_arcane_pyroblast":
                        labels.append("live")
                    yield k, mode, sec, 1, 384, 1928557+sec, labels
                if PROFILES[k]["spec"] == "frost":
                    for sec in (90, 120, 135, 150, 165, 180):
                        yield k, mode, sec, 4, 256, 361523+sec, ["mana", "burst"]
                if k == "jasnah_pure_arcane":
                    for sec in (60, 150, 240):
                        yield k, mode, sec, 1, 384, 867995+sec, ["live", "both", "noSchool"]
            elif phase == "area":
                if PROFILES[k]["spec"] == "frost":
                    for sec in (45, 55, 60, 65, 70, 75, 80, 85, 90, 95, 100, 105, 110, 115, 120, 130, 140, 150, 165, 180):
                        yield k, mode, sec, 4, 192, 504360+sec, ["mana", "burst"]
                if k in ("jasnah_arcane_pyroblast", "jasnah_pure_arcane"):
                    for sec in (30, 40, 45, 50, 55, 60, 70, 75, 90, 105, 120):
                        yield k, mode, sec, 4, 256, 504360+sec, ["mana", "burst"]
            elif phase == "edges":
                edge = {"arcane_pyroblast": (65,53), "pure_arcane": (75,50),
                        "fireball_arcane": (95,80), "frost_9_5_37": (105,100),
                        "frost_18_0_33": (110,105), "frost_incineration": (195,210),
                        "frost_no_wc": (195,210), "frostfire": (68,60),
                        "scorch": (95,90), "scorch_aoe": (95,85)}[k[7:]][mode=="frontier"]
                interval = 2 if edge<=70 else 5 if edge<150 else 15
                for sec in (edge-interval, edge, edge+interval):
                    yield k, mode, sec, 1, 768, 322658+sec, ["mana", "burst"]
            elif phase == "shipped":
                for sec, targets in ((45, 1), (60, 1), (75, 1), (90, 1), (105, 1), (120, 1),
                                     (150, 1), (240, 1), (360, 1), (90, 3), (90, 4), (120, 4), (180, 4)):
                    yield k, mode, sec, targets, 192, 290453+sec+1000*targets, ["before", "shipped"]
            elif phase == "recheck":
                if mode == "frontier":
                    for sec in {"jasnah_frost_9_5_37": (95, 98, 100, 102, 105),
                                "jasnah_arcane_pyroblast": (52, 53, 55, 85, 90, 95)}.get(k, ()):
                        yield k, mode, sec, 1, 4096, 319902+sec, ["before", "live", "burst"]
            elif phase == "school":
                if k == "jasnah_pure_arcane":
                    for sec in (45, 60, 90, 150, 195, 240, 300, 360):
                        yield k, mode, sec, 1, 512, 973821+sec, ["live", "noSchool", "fireOnly", "both"]
            elif phase == "holdout":
                for sec in (45, 50, 55, 60, 65, 75, 85, 90, 95, 100, 105, 110, 115, 120, 150, 195, 205, 240, 360):
                    yield k, mode, sec, 1, 320, 7233672+sec, ["before", "live"]
                for sec in (60, 75, 90, 105, 120, 135, 150, 180):
                    for targets in (3, 4):
                        yield k, mode, sec, targets, 192, 742703+sec, ["before", "live"]
            else:
                raise ValueError(phase)


def run(phase, cases):
    root = OUT / phase
    root.mkdir(exist_ok=True)
    def group(job):
        k, mode, sec, targets, n, seed, labels = job
        records = []
        path = root / f"{k}-{mode}-{sec}-{targets}-{seed}.json.gz"
        done = {}
        for label in labels:
            # The discovery batches predate the change. Use their exact exported
            # baseline for the control even when replaying with the updated lists.
            choice = label
            if phase in ("grid", "confirm", "trace") and label == "live":
                choice = "before"
            d = request(k, mode, sec, targets, n, seed, choice, phase=="trace")
            res = simulate(d)
            if phase == "trace":
                with gzip.open(path, "wt") as f:
                    json.dump(dict(request=d, result=res), f)
                return []
            done[label] = res
            diff = [x-y for x, y in zip(res["values"], done[labels[0]]["values"])]
            records.append(dict(key=k, mode=mode, sec=sec, targets=targets, n=n, seed=seed, label=label,
                                dps=res["mean"], delta=statistics.mean(diff), ci=1.96*statistics.stdev(diff)/math.sqrt(n),
                                oom=res["oom"], **{i: res["uses"].get(i, 0) for i in
                                ("250937","13444","20520","8008","14152","12051","272438","250954")}))
        with gzip.open(path, "wt", compresslevel=2) as f:
            json.dump(done, f, separators=(",", ":"))
        return records
    start = time.monotonic()
    try:
        with ThreadPoolExecutor(max_workers=int(os.environ.get("WORKERS", 5))) as pool, (OUT/(phase+".csv")).open("w") as out:
            writer = None
            total = 0
            for i, rows in enumerate(pool.map(group, cases), 1):
                if rows:
                    if not writer:
                        writer = csv.DictWriter(out, fieldnames=rows[0].keys())
                        writer.writeheader()
                    writer.writerows(rows)
                    out.flush()
                    total += sum(x["n"] for x in rows)
                if i%20 == 0 or i == len(cases):
                    print(phase, i, "/", len(cases), total, "iterations", round(time.monotonic()-start,1), flush=True)
    finally:
        close()


if __name__ == "__main__":
    phase = sys.argv[1]
    run(phase, list(jobs(phase)))
