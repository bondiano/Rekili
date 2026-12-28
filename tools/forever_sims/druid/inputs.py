"""Restoration test profiles at level 60, with EV-0274's logged talents."""

import json
from build import SRC

base = SRC / "ui/specs/priest/healer"
fixture = json.loads((base / "builds/holy_testing.build.json").read_text())
gear = json.loads((base / "gear_sets/preraid.gear.json").read_text())
gear["items"][-1] = {}  # Druids cannot use the priest's wand.
talents = "45302001--3553005103113051"
ranks = {9841: 10, 9858: 9, 8941: 5, 9889: 10, 5188: 4, 1238215: 3}
rotations = {
    "legacy": [9841, 5188],
    "tank": [9858, 9841, 18562, 9889],
    "raid": [1238215, 9841, 8941, 18562, 5188],
}
kits = {"base": [250333, 250341], "owl": [250333, 250341, 250337],
        "empty": [], "lower": [250332, 250340], "no_cleric": [250341],
        "no_blood": [250333], "sages": [250333, 250341, 250338],
        "whale": [250333, 250341, 250348], "spirit": [250333, 250341, 250347]}


def check(a, sign, b):
    return {"cmp": {"lhs": {a: {}} if isinstance(a, str) else a, "op": "Op"+sign,
                    "rhs": {"const": {"val": str(b)}}}}


def cast(spell, *conditions, item=False):
    key = {"itemId": spell} if item else {"spellId": spell}
    if spell in ranks:
        key["rank"] = ranks[spell]
    action = {"castSpell": {"spellId": key}}
    if not item:
        action["castSpell"]["target"] = {"type": "Player", "index": int(spell != 29166)}
    if conditions:
        action["condition"] = {"and": {"vals": list(conditions)}}
    return {"action": action}


def stock(sec):
    if sec <= 90:
        return "emergency"
    return "early" if 270 <= sec <= 330 else "normal"


def request(profile, sec, kit, timing, n, seed, innervate=True):
    cons = {"foodId": 250066, "flaskId": 13511, "mhImbueId": 20747, "elixirIds": kits[kit]}
    apl = []
    no_rune = timing.endswith("_solo")
    timing = timing.removesuffix("_solo")
    mender = timing.startswith("mender")
    if mender:
        cons["offensivePotId"] = 250949
        apl.append(cast(250949, check("currentTime", "Ge", timing[6:]+"s"),
                        check("currentTime", "Lt", "120s"), check("currentHealthPercent", "Gt", "35%"), item=True))
    if mender or timing in ("pot", "rune", "current"):
        mode = stock(sec)
    else:
        mode = timing
    if innervate:
        apl.append(cast(29166, check("currentManaPercent", "Lt", "50%")))
    for item, amount, name in [(13444, 2250, "resourcePotId"), (20520, 1500, "conjuredId")]:
        if mode == "none" or ((timing == "pot" or no_rune) and item == 20520) or (timing == "rune" and item == 13444):
            continue
        cons[name] = item
        deficit = {"math": {"lhs": {"maxMana": {}}, "op": "OpSub", "rhs": {"currentMana": {}}}}
        if mode != "early":
            regen = {"math": {"lhs": {"currentManaRegen": {}}, "op": "OpMul", "rhs": {"const": {"val": "5"}}}}
            deficit = {"math": {"lhs": deficit, "op": "OpSub", "rhs": regen}}
        checks = [check(deficit, "Ge", amount)]
        if mode == "normal":
            checks.append(check("currentManaPercent", "Lt", "60%"))
        if mode == "emergency":
            checks.append(check("currentManaPercent", "Lt", "15%"))
        if item == 13444:
            checks.append(check("currentHealthPercent", "Gt", "35%"))
            if mender:
                checks.append(check("currentTime", "Ge", "120s"))
        else:
            checks += [check("currentHealth", "Ge", 2500), check("currentHealthPercent", "Ge", "70%")]
        apl.append(cast(item, *checks, item=True))
    apl += [cast(i) for i in rotations[profile]]
    player = {k: fixture["player"][k] for k in ("apiVersion", "buffs", "profession1", "profession2",
                                                 "reactionTimeMs", "reactionTimeMaxMs", "distanceFromTarget")}
    player.update({"name": profile, "class": "ClassDruid", "race": "RaceWindshaperSkyborne",
                   "talentsString": talents, "equipment": gear, "consumables": cons,
                   "restorationDruid": {"options": {"classOptions": {"innervateTarget": {}}}},
                   "rotation": {"type": "TypeAPL", "priorityList": apl}})
    return {"raid": {"parties": [{"players": [player], "buffs": fixture["partyBuffs"]}, {}],
                     "buffs": fixture["raidBuffs"], "targetDummies": 9},
            "encounter": dict(fixture["encounter"], duration=sec, durationVariation=0),
            "simOptions": {"iterations": n, "randomSeed": seed, "saveAllValues": True}}
