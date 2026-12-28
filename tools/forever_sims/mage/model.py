"""Compile the shipped Jasnah lists to WoWSims APL, including the two HUD modes."""
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
from mage_profiles.generate import SPELLS, player

OUT = Path(os.environ.get("MAGE_OUT", ROOT / "build/Exact/mages")).resolve()
SRC = Path(os.environ.get("SS", ROOT / "build/Resim/forever")).resolve()
LUA = os.environ.get("LUA", ROOT / ".lua/bin/lua")
# Trainer ranks in the phase-one loadouts.
IDS = SPELLS
ITEMS = {"dark_rune": [20520], "major_mana_potion": [13444],
         "mana_gem": [8008, 8007, 5513, 5514], "robe_of_the_archmage": [14152],
         "major_spellblasting_potion": [250937], "potion_of_elemental_purging": [250954]}
# These are the only unheld items / unlearned racials allowed in the input.
ABSENT = {"mana_potion", "demonic_rune", "eureka", "blood_fury", "berserking"}
AURAS = dict(arcane_blast=400573, fingers_of_frost=400669, combustion=11129,
             frigid_power=1326891, ice_barrier=13033, heating_up=400625,
             missile_barrage=400589, presence_of_mind=12043, arcane_power=12042,
             clearcasting=12536, energized=1270842, innervate=29166, evocation=12051,
             winters_chill=-12579, fire_vulnerability=-22959)
EXPORT = """
local k, ns = {}, {}
function GetLocale() return "enUS" end
for _,file in ipairs({"Catalog","Timings","Model"}) do
    assert(loadfile("src/Rekili/UI/Supplies/" .. file .. ".lua"))("Rekili",ns)
end
assert(loadfile("src/Rekili_JasnahMage/Priorities.lua"))("Rekili_JasnahMage",k)
for _,p in ipairs(k.packs) do
    local policy = assert(ns.Supplies.Timing("MAGE:"..p.spec,p.name))
    local id = p.id:gsub("jasnah%-mage%-","jasnah_"):gsub("%-%d+%-%d+%-%d+$", function(t)
        if p.spec=="frost" then return t end
        return ""
    end):gsub("%-","_")
    local front = policy.frontier or policy
    local area = front.area or front
    local band = area.opener or {}
    print("PACK",id,p.spec,p.name,policy.manaFrom or 0,policy.remaining or 0,policy.delay or 1,
        front.manaFrom or 0,area.manaFrom or 0,band[1] or 0,band[2] or 0)
    for _,list in ipairs({"precombat","default","consumables","aoe","frontier","frontier_aoe"}) do
        for i,x in ipairs(p.lists[list] or {}) do
            assert(x.enabled)
            print(list,x.action,x.criteria or "true",x.list_name or "",x.interrupt_if or "")
        end
    end
end
"""


def load():
    packs = {}
    raw = subprocess.check_output([LUA, "-e", EXPORT], cwd=ROOT, text=True)
    for row in raw.splitlines():
        key, *args = row.split("\t")
        if key == "PACK":
            name, spec, title, cutoff, remaining, delay, front, area, start, end = args
            p = packs[name] = dict(spec=spec, title=title, cutoff=int(cutoff),
                                   remaining=int(remaining), delay=int(delay), lists={},
                                   front=int(front), area=int(area), band=[int(start), int(end)])
        else:
            p["lists"].setdefault(key, []).append(args)
    assert len(packs) == 10
    return packs


def flatten(pack, frontier):
    def descend(name, parent=None):
        for act, cond, sub, clip in pack["lists"][name]:
            if act == "run_action_list":
                assert name == "default" and cond == "mage_frontier" and sub == "frontier"
                if frontier:
                    yield from descend(sub)
                    return
                continue
            if parent:
                cond = f"({parent})&({cond})"
            if act == "call_action_list":
                yield from descend(sub, cond)
            else:
                yield act, cond, clip
    return list(descend("default"))


def variables(key, p, frontier, known):
    fire = p["spec"] == "fire"
    pure = key == "jasnah_pure_arcane"
    boolean = lambda x: str(x).lower()
    area = "false" if frontier and key == "jasnah_scorch_aoe" else f"s.aoe({boolean(frontier)})"
    table = {
        "true": "true", "time": "s.now()", "fight_remains": "s.remains()",
        "target.time_to_die": "s.remains()", "mana.lo": "s.mana()", "mana.deficit": "s.deficit()",
        "mana.pct_lo": "s.pct()", "target.within10": "(s.u.StartDistanceFromTarget<=10)",
        "target.outside10": "(s.u.StartDistanceFromTarget>10)",
        "mage_barrier_due": "(s.left(1326891)<=3)", "mage_opening": "s.opening()",
        "mage_after_blizzard": "(s.since(10187)<15 && s.since(10187)<s.since(10161))",
        "mage_blast_margin": "0.2", "mage_stack_cap": "s.cap()", "mage_pure_cap": "4",
        "mage_explosion_rank": "0", "mage_low_arcane": "s.saving(40)", "mage_low_fire": "s.saving(30)",
        "mage_mana_reserve": "s.reserve()", "mage_prefer_rune": "s.preferRune()",
        "mage_hold_wrath": ("(!s.up(12043) && s.cd(10199)>0 && s.cd(10199)<=1.5 && s.mana()>=s.cost(10199))"
                            if frontier and key == "jasnah_arcane_pyroblast" else "false"),
        "mage_elemental": "(s.u.CurrentTarget.MobType==proto.MobType_MobTypeElemental)",
        "buff.casting.up": "s.u.hardcastRuns(s.sim)",
        "buff.casting.remains": "(s.u.Hardcast.Expires-s.sim.CurrentTime).Seconds()",
        "spell_queue_window": "MaxSpellQueueWindow.Seconds()",
        "talent.improved_scorch.enabled": boolean(fire),
        "talent.winters_chill_talent.enabled": boolean(key != "jasnah_frost_no_wc"),
    }
    # Stationary, healthy caster, safe aggro, no immunities, both potions in bags.
    for token in ("boss group fight_remains_known mage_has_mana_potion mage_has_major_mana_potion "
                  "buff.movement.down buff.potion_of_elemental_purging.down").split():
        table[token] = "true"
    for token in ("aggro mage_burn mage_before_pull mage_fresh_pack mage_save_potion mage_save_healthstone "
                  "mage_arcane_avoid mage_fire_avoid mage_frost_avoid buff.movement.up debuff.power_overwhelming.up").split():
        table[token] = "false"
    for key2 in ("arcane_explosion", "blizzard", "flamestrike"):
        table["mage_aoe_" + key2] = area
    filler = ("blast" if pure else "scorch") if frontier else ("frostbolt" if pure else "fireball")
    for option in ("blast", "scorch", "fireball", "frostbolt"):
        table["mage_fill_" + option] = boolean(option == filler)
    for k, i in IDS.items():
        table["mage_can_spend_" + k] = f"s.spend({i},{boolean(fire)})"
        for prop, val in dict(known=boolean(k in known), disabled="false", in_range=boolean(k in known),
                              cost=f"s.cost({i})", cast=f"s.cast({i})", executing=f"s.executing({i})",
                              cooldown=f"s.spell({i}).FullCooldown().Seconds()", time_since=f"s.since({i})").items():
            table[f"action.{k}.{prop}"] = val
        table[f"cooldown.{k}.ready"] = f"(s.cd({i})==0)"
        table[f"cooldown.{k}.remains"] = f"s.cd({i})"
    for aura, i in AURAS.items():
        for prop, val in dict(stack=f"s.stacks({i})", up=f"s.up({i})", down=f"!s.up({i})",
                              remains=f"s.left({i})").items():
            table[("debuff." if i < 0 else "buff.") + aura + "." + prop] = val
    return table


def translate(expr, table):
    """Same operator precedence as Go for the subset used in Priorities.lua."""
    tokens = re.findall(r"[a-z_][\w.]*|\d+(?:\.\d+)?|\|\||>=|<=|!=|[!&<>=+*()]", expr)
    if "".join(tokens) != expr:
        raise ValueError(f"unrecognised expression: {expr}")
    return "".join(table[x] if x[0].isalpha() else {"&": "&&", "=": "=="}.get(x, x) for x in tokens)


def frontier_hud(key, p, style):
    """HUD.lua cooldown lights and Supplies Advisor, with full HP and both items ready initially."""
    spec, pure = p["spec"], key == "jasnah_pure_arcane"
    evo = {"fire": "s.evo(true)", "frost": "5", "arcane": "10"}[spec]
    rows = []
    if spec == "arcane":
        if pure:
            rows.append(("presence_of_mind", "s.cd(1326082)==0"))
        rows.append(("arcane_power", "s.cd(1326082)==0" if pure else "s.stacks(400573)>=2 && s.stacks(400625)>=2"))
        window = "s.up(12042)"
    elif spec == "fire":
        if key != "jasnah_frostfire":
            rows.append(("combustion", "s.stacks(-22959)>=5"))
        window = "s.stacks(-22959)==5" if key == "jasnah_frostfire" else "s.up(11129)"
    else:
        if key != "jasnah_frost_no_wc":
            rows.append(("cold_snap", "s.cd(10161)>=7 || (s.aoe(true) && s.cd(10161)>=5)"))
        window = "s.up(400669)"
    length = "s.sim.Duration.Seconds()"
    short = f"s.remains()<={p['remaining']}" if p["remaining"] else f"{length}<{p.get('front', p['cutoff'])}"
    if p.get("area") != p.get("front"):
        start, end = p["band"]
        group = f"{length}<{p['area']} || ({length}>={start} && {length}<={end})"
        short = f"(s.u.Env.TotalTargetCount()>=4 && ({group})) || (s.u.Env.TotalTargetCount()<4 && {short})"
    if style in ("mana", "burst", "early"):
        short = "false" if style == "mana" else "true"
    delay = p["delay"]
    if style == "early":
        window, delay = "true", 1
    # ManaItem lights the first *ready* gem with 5% headroom. Once it
    # is gone the independent advisor can use the rune in the next cycle.
    rows += [("ruby", "s.ruby() && s.deficit()>=1200+s.u.MaxMana()*0.05"),
             ("potion_of_elemental_purging", "s.u.CurrentTarget.MobType==proto.MobType_MobTypeElemental && s.now()>=1 && s.pct()>=60"),
             ("major_spellblasting_potion", f"s.now()>={delay} && s.pct()>=60 && ({short}) && ({window})"),
             ("major_mana_potion", f"s.deficit()>=2250 && (s.pct()<60 || !({short}) || s.deficit()>=2250+0.05*s.u.MaxMana())"),
             ("dark_rune", "s.safeRune() && s.deficit()>=1500 && !(s.now()<120 && s.ruby())"),
             ("evocation", f"s.pct()<={evo}")]
    return rows


def native_items(act, expr, style, table):
    if act == "major_spellblasting_potion":
        if style == "mana":
            return "false"
        if style == "early":
            expr = "time>=1&mana.pct_lo>=60&target.time_to_die>=8"
        elif style == "burst":
            table = dict(table, mage_has_mana_potion="false")
    cond = translate(expr, table)
    gate = {"dark_rune": "s.fits(1500)", "major_mana_potion": "s.fits(2250)",
            "robe_of_the_archmage": "s.deficit()>=625"}.get(act)
    return f"({cond}) && {gate}" if gate else cond


def original_policies(packs):
    """Keep the former potion conditions, sharing the unchanged spell priorities."""
    snapshot = json.loads((HERE / "baseline.json").read_text())
    old = copy.deepcopy(packs)
    for key, p in old.items():
        for field in ("front", "area", "band"):
            del p[field]
        cutoff, remaining, condition = snapshot["profiles"][key]
        p.update(cutoff=cutoff, remaining=remaining)
        item = p["lists"]["consumables"][5]
        assert item[0] == "major_spellblasting_potion"
        item[1] = snapshot["conditions"][condition]
    digest = hashlib.sha256(json.dumps(old, sort_keys=True).encode()).hexdigest()
    if digest != snapshot["sha256"]:
        raise ValueError("Spell priorities changed. Review the historical comparison before rebuilding.")
    return old


def compile_all():
    known = json.loads((OUT / "known.json").read_text())
    packs = load()
    assert set(known) == set(packs)
    baseline = original_policies(packs)
    predicates, compiled = {}, {}
    def check(code):
        tag = predicates.setdefault(code, "jasnah_" + str(len(predicates)))
        return {"const": {"val": tag}}
    for key, pack in packs.items():
        data = json.loads((OUT / "inputs" / (key + ".json")).read_text())
        gear = {x.get("id") for x in player(data)["equipment"]["items"]}
        compiled[key] = {}
        for mode in ("standard", "frontier"):
            frontier = mode == "frontier"
            table = variables(key, pack, frontier, known[key])
            for style in ("live", "mana", "burst", "early", "before"):
                source = baseline[key] if style == "before" else pack
                actions = []
                if frontier:
                    actions.extend((act, cond, "") for act, cond in frontier_hud(key, source, style))
                for act, cond, clip in flatten(source, frontier):
                    if act not in ABSENT and act not in IDS and act not in ITEMS and act != "use_items":
                        raise ValueError(f"unmapped action {act}")
                    code = native_items(act, cond, style, table)
                    if act in ABSENT or act in IDS and act not in known[key]:
                        continue
                    if act == "robe_of_the_archmage" and 14152 not in gear:
                        continue
                    if act.startswith("arcane_explosion_rank"):
                        assert "mage_explosion_rank=" in cond
                        continue  # default highest rank
                    actions.append((act, code, clip))
                lines = []
                for act, code, clip in actions:
                    if act == "use_items":
                        # Only equipment, never the simulator's fallback potion/racials.
                        lines.append({"action": {"condition": check(code), "castSpell": {"spellId": {"itemId": 272438}}}})
                        continue
                    if act in IDS and act not in known[key]:
                        raise ValueError((key, act))
                    ids = [8008] if act == "ruby" else ITEMS.get(act) or [IDS[act]]
                    for i in ids:
                        ref = {"spellId" if act in IDS else "itemId": i}
                        spell = {"spellId": ref}
                        if clip:
                            spell["interruptIf"] = check(translate(clip, table))
                        line = {"channelSpell" if clip else "castSpell": spell, "condition": check(code)}
                        lines.append({"action": line})
                compiled[key][mode + "-" + style] = lines
    (OUT / "lists.json").write_text(json.dumps(packs, indent=2))
    (OUT / "apl.json").write_text(json.dumps(compiled))
    (OUT / "values.json").write_text(json.dumps({tag: code for code, tag in predicates.items()}, indent=2))
    return predicates


def build():
    predicates = compile_all()
    core = SRC / "sim/core"
    for name, digest in {"spell.go": "a62973f016f45576e21acb63453a74a1d3660fb0f1f0f5a77550775b62ce465e",
                         "apl_value.go": "d1089543c3c269143b6ad2faac85a1027541c4d7864a7291c135b524ae97aae8"}.items():
        if hashlib.sha256((core / name).read_bytes()).hexdigest() != digest:
            raise ValueError(f"{name} differs from WoWSims Forever 123a7bd")
    files = {}
    def replace(name, code):
        target = OUT / name
        target.write_text(code)
        files[str(core / name)] = str(target)
    def patch(name, edits):
        text = (core / name).read_text()
        for before, after in edits.items():
            assert text.count(before) == 1, before
            text = text.replace(before, after)
        replace(name, text)
    patch("spell.go", {"type Spell struct {": "type Spell struct {\n jasnahLast time.Duration",
                       "spell.casts++": "spell.casts++\n spell.jasnahLast=sim.CurrentTime"})
    hook = "case *proto.APLValue_Const:"
    patch("apl_value.go", {hook: hook + """
        if k:=config.GetConst().Val; len(k)>7 && k[:7]=="jasnah_" {
            return &jasnahValue{key:k,u:rot.unit}
        }"""})
    switch = '\n'.join(f'case "{v}": return {k}' for k, v in predicates.items())
    replace("jasnah.go", (HERE / "state.go.in").read_text().replace("// GENERATED", switch))
    overlay = OUT / "overlay.json"
    overlay.write_text(json.dumps({"Replace": files}))
    subprocess.run(["gofmt", "-w", OUT / "jasnah.go"], check=True)
    subprocess.run(["go", "build", "-mod=readonly", "-tags=with_db", "-overlay=" + str(overlay),
                    "-o", OUT / "cli", HERE.parent / "druid/batch.go"], cwd=SRC,
                   env=dict(os.environ, GOMAXPROCS="3", GOPROXY="off"), check=True)
    print(f"Compiled 10 profiles, 2 modes, {len(predicates)} predicates")


if __name__ == "__main__":
    build()
