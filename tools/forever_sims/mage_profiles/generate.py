"""Generate Jasnah ST inputs and castable action sets for the priority interpreter."""
import argparse
import copy
import json
from pathlib import Path
import re
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FIXTURES = json.loads((HERE / "loadouts.json").read_text())
TREES = json.loads((ROOT / "tests/Forever/fixtures/talent_trees/mage.json").read_text())

# Spell ladders in Rekili_Mage/Mage.lua and sim/mage/spell_data_auto_gen.go.
SPELLS = {
    "arcane_blast": 1239700, "arcane_explosion": 10202, "arcane_missiles": 10212,
    "arcane_power": 12042, "arcane_wrath": 1326082, "blast_wave": 13021,
    "blizzard": 10187, "cold_snap": 12472, "combustion": 11129,
    "cone_of_cold": 10161, "evocation": 12051, "fire_blast": 10199,
    "fireball": 10151, "fireball_rank1": 133, "fireball_rank2": 143,
    "flamestrike": 10216, "frostbolt": 10181, "frostfire_bolt": 1237313,
    "ice_barrier": 13033, "ice_lance": 1240047, "presence_of_mind": 12043,
    "pyroblast": 18809, "scorch": 10207, "read_ley_line": 1259705,
    **{f"arcane_explosion_rank{i}": n for i, n in enumerate((1449, 8437, 8438, 8439, 10201), 1)},
}

# Talent-gated actions are checked in both directions against ComputeStats.
GATED = {"arcane_blast", "arcane_power", "arcane_wrath", "blast_wave", "cold_snap",
         "combustion", "ice_barrier", "ice_lance", "presence_of_mind", "pyroblast"}


def player(req):
    return req["raid"]["parties"][0]["players"][0]


def spellbook(forever, inputs):
    cmd = ["go", "run", "-mod=readonly", "-tags=with_db", HERE / "spells.go", *inputs]
    ids = json.loads(subprocess.check_output(cmd, cwd=forever))
    for key, book in ids.items():
        assert 272438 in book["Items"], key
        assert (14152 in book["Items"]) == (key not in {"jasnah_arcane_pyroblast", "jasnah_pure_arcane"}), key
    return {key: sorted(name for name, spell in SPELLS.items() if spell in known["Spells"])
            for key, known in ids.items()}


# Pack suffix, legal ranks, ST opening spell. Keep the historical trainer ranks.
PROFILES = {
    "frost_9_5_37": ("frost-9-5-37", "203004-5-053500032121331251", "frostbolt"),
    "frost_18_0_33": ("frost-18-0-33", "2032250100003--053500001121331251", "frostbolt"),
    "frost_incineration": ("frost-incineration", "203205-3-053500031121331251", "frostbolt"),
    "frost_no_wc": ("frost-no-wc", "203205-3-253500133121331201", "frostbolt"),
    "arcane_pyroblast": ("arcane-pyroblast-32-16-3", "050205203100311531-525000012001-003", "arcane_wrath"),
    "pure_arcane": ("pure-arcane-38-10-3", "050225223102311531-55-003", "arcane_blast"),
    "fireball_arcane": ("fireball-arcane-16-32-3", "0502052001001-55500001230133031-003", "pyroblast"),
    "scorch": ("scorch-17-31-3", "0502052001002-50500301230133131-003", "pyroblast"),
    "scorch_aoe": ("scorch-aoe-17-31-3", "0502050030002-50500301230133131-003", "pyroblast"),
    "frostfire": ("frostfire", "-5550000123011303-2035010311013002", "pyroblast"),
}


def talents(build):
    parts = build.split("-")
    totals = [sum(map(int, part)) for part in parts]
    assert len(parts) == 3 and sum(totals) == 51, build
    ranks = {}
    for tree, part in zip(TREES, parts):
        nodes = tree["talents"]
        assert len(part) <= len(nodes)
        rows, filled = {}, set()
        for node, rank in zip(nodes, map(int, part.ljust(len(nodes), "0"))):
            loc = node["location"]
            row = loc["rowIdx"]
            assert rank <= node["maxPoints"], (build, node["fieldName"])
            if rank:
                assert sum(n for k, n in rows.items() if k < row) >= 5 * row, (build, row)
                if parent := node.get("prereqLocation"):
                    assert (parent["rowIdx"], parent["colIdx"]) in filled, (build, node["fieldName"])
            if rank == node["maxPoints"]:
                filled.add((row, loc["colIdx"]))
            rows[row] = rows.get(row, 0) + rank
            field = re.sub(r"([A-Z])", r"_\1", node["fieldName"]).lower()
            ranks[field] = rank
    ranks["improved_fireball"] = ranks.pop("accelerant")
    ranks["winters_chill_talent"] = ranks.pop("winters_chill")
    return totals, ranks


def prepare(name, build, opener):
    req = copy.deepcopy(FIXTURES["base"])
    if name == "jasnah_arcane_pyroblast":
        req["encounter"]["targets"] = FIXTURES["arcanePyroTarget"]
    spec = "frost" if opener == "frostbolt" else "fire" if opener == "pyroblast" else "arcane"
    distance = 20
    if spec == "frost":
        distance = 28 if name in ("jasnah_frost_incineration", "jasnah_frost_no_wc") else 8
    mage = player(req)
    mage.update(name=name, talentsString=build, distanceFromTarget=distance, equipment=FIXTURES["gear"][spec])
    # prepare() in Priorities.lua chooses the school elixir independently of gear.
    school = 17708 if opener in {"frostbolt", "arcane_blast"} else 6373
    mage["consumables"]["elixirIds"] = [13454, 250348, 250341, school]
    if opener == "frostbolt":
        # Preserve Ice Barrier, the hasted GCD and the projectile travel offset.
        pre = mage["rotation"]["prepullActions"]
        assert [x["action"]["castSpell"]["spellId"]["spellId"] for x in pre] == [13033, 10181]
    else:
        # No racial before Arcane Wrath. Pyroblast precedes Fireball if learned.
        spell = {"spellId": {"spellId": SPELLS[opener]}}
        mage["rotation"]["prepullActions"] = [{
            "action": {"castSpell": spell},
            "doAtValue": {"math": {"op": "OpMul", "lhs": {"spellCastTime": spell},
                                  "rhs": {"const": {"val": "-1"}}}},
        }]
    return req


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--forever", type=Path, default=ROOT / "build/Resim/forever")
    parser.add_argument("--output", type=Path, default=ROOT / "build/Exact/mages")
    parser.add_argument("--lua", default=ROOT / ".lua/bin/lua")
    opts = parser.parse_args()
    inputs = opts.output.resolve() / "inputs"
    inputs.mkdir(parents=True, exist_ok=True)
    rows, expected = [], {}
    for key, (pack, build, opener) in PROFILES.items():
        name = "jasnah_" + key
        totals, ranks = talents(build)
        cursor = " ".join(f"{k}={v}" for k, v in ranks.items())
        rows.append(" ".join(["jasnah-mage-" + pack, build, *map(str, totals), cursor]))
        expected[name] = {s for s in SPELLS if s not in GATED or ranks[s]}
        req = prepare(name, build, opener)
        (inputs / (name + ".json")).write_text(json.dumps(req, indent=2) + "\n")
    subprocess.run([opts.lua, HERE / "selectors.lua"], cwd=ROOT, input="\n".join(rows),
                   check=True, text=True)
    known = spellbook(opts.forever, [inputs / (k + ".json") for k in expected])
    for key, actions in expected.items():
        assert actions == set(known[key]), (key, actions.symmetric_difference(known[key]))
    (inputs.parent / "known.json").write_text(json.dumps(known, indent=2, sort_keys=True) + "\n")
    print(f"Verified {len(known)} profiles, selectors, castable spells and equipment")


if __name__ == "__main__":
    main()
