"""Build the pinned WoWSims batch engine without touching its source tree."""

import hashlib
import json
import os
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
SRC = Path(os.environ.get("SS", HERE / "../../../build/Resim/forever")).resolve()
OUT = Path(os.environ.get("OUT", HERE / "../../../build/Exact/druid")).resolve()

# The upstream archive has no .git directory. Check the overlay inputs directly.
PIN = {
    "sim/druid/restoration/restoration.go": "045795178bbc9c371888da22412a84e4a7a29d083d578be6d719dc11905d4f62",
    "sim/druid/omen_of_clarity.go": "9d7c291c546451bccee90a24b3dc63a2cbff5426cc49e8adf7bd22e3c5197339",
    "sim/core/spelldata/spells_auto_gen.go": "9aedf8d3e6b239fbf347ff5da0840a87c7b6d27ab21a33466912b69d19d595fe",
    "ui/specs/priest/healer/builds/holy_testing.build.json": "606083cdfcccaeb458cefc6be5f8c41a903d7554f848bf72dc32e2bb82f14644",
    "ui/specs/priest/healer/gear_sets/preraid.gear.json": "e9e8be6e37dd4a64a8c049da8d1444a5ea46392bbfcf83687c34f4d9cce8b38b",
}


def build():
    for path, digest in PIN.items():
        if hashlib.sha256((SRC / path).read_bytes()).hexdigest() != digest:
            raise ValueError(f"{path} differs from WoWSims Forever 123a7bd")
    OUT.mkdir(parents=True, exist_ok=True)
    druid = SRC / "sim/druid"
    replace = {str(druid / "restoration" / name): str(HERE / name)
               for name in ("heals.go", "effective.go")}

    def inject(path, anchor, code):
        source = (druid / path).read_text()
        assert source.count(anchor) == 1, path
        dest = OUT / Path(path).name
        dest.write_text(source.replace(anchor, anchor + code))
        replace[str(druid / path)] = str(dest)

    inject("restoration/restoration.go", "resto.Druid.RegisterCasterSpells()", "\n\tresto.registerHeals()\n\tresto.registerEffectiveHealing()")
    # EV-0020. The native cast trigger already handles speed, ICD and batching.
    inject("omen_of_clarity.go", "rolls = sim.Environment.ActiveTargetCount()", """
            case spell.SpellID == 1238215:
                for _, a := range druid.Party.PlayersAndPets {
                    if a.GetCharacter().IsEnabled() { rolls++ }
                }
            case spell.ProcMask.Matches(core.ProcMaskSpellHealing) && spell.ClassFlags.Family == 7:
                rolls = 1""")
    overlay = OUT / "overlay.json"
    overlay.write_text(json.dumps({"Replace": replace}))
    subprocess.run(["go", "build", "-tags=with_db", "-mod=readonly", "-overlay=" + str(overlay),
                    "-o", str(OUT / "cli"), str(HERE / "batch.go")], cwd=SRC,
                   env=dict(os.environ, GOMAXPROCS="2", GOPROXY="off"), check=True)
    (OUT / "sources.json").write_text(json.dumps(PIN, indent=2) + "\n")


if __name__ == "__main__":
    build()
