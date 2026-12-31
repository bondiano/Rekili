"""Bundle the locally supplied meshes into a standalone, offline WebGL guide."""

import base64
import json
import mimetypes
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ASSETS = ROOT / "models/wowfguides/onyxias-lair/3d/onyxia"


def build(dest):
    meshes = {key: json.loads((ASSETS / (key + ".json")).read_bytes())
              for key in ("onyxia", "onyfly", "arena", "whelp")}
    meshes["arena"] = meshes["arena"]["wmo"]
    if meshes["onyxia"]["m"] != meshes["onyfly"]["m"] or meshes["onyxia"]["u"] != meshes["onyfly"]["u"]:
        raise ValueError("The two poses must have matching topology")
    textures = {}
    for model in meshes.values():
        for group in model["m"]:
            name = group["t"]
            if Path(name).name != name or Path(name).suffix not in (".png", ".jpg"):
                raise ValueError(name)
            content = base64.b64encode((ASSETS / name).read_bytes()).decode("ascii")
            textures[name] = f"data:{mimetypes.guess_type(name)[0]};base64,{content}"
    payload = json.dumps(dict(meshes=meshes, textures=textures), separators=(",", ":")).replace("<", "\\u003c")
    html = (HERE / "Lair.html").read_text(encoding="utf-8")
    code = "\n".join((HERE / f).read_text(encoding="utf-8") for f in ("LairMesh.js", "Lair.js"))
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(html.replace("/* SCRIPT */", code).replace("/* DATA */", payload), encoding="utf-8")


if __name__ == "__main__":
    build(Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / ".release/Rekili-Onyxia.html")
