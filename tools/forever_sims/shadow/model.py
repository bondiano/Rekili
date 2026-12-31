"""Compile the level-60, grouped, stationary Shadow (Wowhead) APL into WoWSims."""
import hashlib
import json
import os
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SRC = ROOT / 'src/Rekili_Priest/APLs/Shadow (Wowhead).simc'
SIM = Path(os.getenv('SS', ROOT / 'build/Resim/forever')).resolve()
OUT = Path(os.getenv('SHADOW_OUT', ROOT / 'build/Exact/shadow')).resolve()
BATCH = HERE.parent / 'druid/batch.go'
SPELL = dict(power_word_shield=10901, shadowform=15473, fade_spell=10942, mind_blast=10947, shadow_word_pain=10894,
             devouring_plague=19280, shadow_word_death=1309636, vampiric_embrace=15286, mind_flay=18807)


def read_apl(path):
    lines = [s for s in path.read_text().splitlines() if s and not s.startswith('#')]
    # Conditions in window.go.in are specialized to this exact pack. Require a
    # translation review for ANY change, including the branches unreachable here.
    if hashlib.sha256('\n'.join(lines).encode()).hexdigest() != '3d49626c72a14f0da3fa5cf4de9cbb1b2314ce5584451439523ed05fe72210fe':
        raise ValueError('Shadow APL changed, review all conditions before running')
    return [s.split('=', 1)[1].lstrip('/') for s in lines]


LINES = read_apl(SRC)
STEPS = next(s for s in LINES if s.startswith('sequence,')).split(':')[1:]


def build():
    OUT.mkdir(parents=True, exist_ok=True)
    core = SIM / 'sim/core'
    replacements = {}
    pinned = {
        core / 'apl.go': '9466d562a3645ecbe29518f3739e24cda457bde1bf56e5e7fed89758f14589f4',
        core / 'spell.go': 'a62973f016f45576e21acb63453a74a1d3660fb0f1f0f5a77550775b62ce465e',
        SIM / 'sim/priest/priest.go': '005cc27be0dbe2d77d2d14a89128c93489052d7d9352c2d7c840116984be886f',
    }
    for path, digest in pinned.items():
        if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(f'expected WoWSims Forever 123a7bd: {path}')

    def add(name, source):
        (OUT / name).write_text(source)
        replacements[str(core / name)] = str(OUT / name)

    def patch(name, edits):
        text = (core / name).read_text()
        for old, new in edits:
            if text.count(old) != 1:
                raise ValueError(f'pinned source mismatch: {name} {old}')
            text = text.replace(old, new)
        add(name, text)

    # The DPS agent normally omits the priest's healing spells. Reuse its
    # native Shield implementation, with Weakened Soul and the real mana cost.
    priest = SIM / 'sim/priest/priest.go'
    src = priest.read_text()
    signature = 'func (priest *Priest) Initialize() {'
    assert src.count(signature) == 1
    (OUT / 'priest.go').write_text(src.replace(signature, signature + '\n priest.registerPowerWordShield()'))
    replacements[str(priest)] = str(OUT / 'priest.go')
    patch('apl.go', [
        ('type APLRotation struct {', '''type APLRotation struct {
    shadow shadowWindow
    shadowRows []*proto.APLListItem'''),
        ('// Parse priority list', '''if len(config.PriorityList)>0 && config.PriorityList[0].Notes=="advisor" {
        rotation.shadowRows=config.PriorityList
    }
    // Parse priority list'''),
        ('rot.inLoop = false', 'rot.inLoop = false\n rot.shadow = shadowWindow{}'),
        ('apl.lookLine = i\n\t\tif !(held', '''apl.lookLine = i
        if apl.shadowRows != nil && !apl.shadowAllowed(sim, i, action) {continue}
        if !(held'''),
    ])
    patch('spell.go', [('spell.casts++', '''spell.casts++
    if rot:=spell.Unit.Rotation;rot!=nil && rot.shadowRows!=nil && spell.Tag==0 {
        rot.shadow.confirm(sim.CurrentTime,spell.SpellID)
    }''')])
    add('rekili_shadow.go', (HERE / 'window.go.in').read_text() + '\nvar openerSteps = [...]int32{' +
        ','.join(str(SPELL[s]) for s in STEPS) + '}\n')
    overlay = OUT / 'overlay.json'
    overlay.write_text(json.dumps({'Replace': replacements}))
    subprocess.run(['go', 'build', '-mod=readonly', '-overlay', overlay, '-tags=with_db',
                    '-o', OUT / 'shadow', BATCH], cwd=SIM, check=True,
                   env={**os.environ, 'GOMAXPROCS': '3', 'GOPROXY': 'off'})


def val(v):
    return {'const': {'val': str(v)}}


def cmp(a, op, b):
    return {'cmp': {'op': 'Op' + op, 'lhs': a, 'rhs': val(b)}}


def request(sec, targets=1, n=1, seed=493201, kit='plan', delay=6, rune_from=195,
            rune_deficit=1500, mana_deficit=2250, mode='advisor', debug=False,
            elemental=False, dynamite=0, rune_after=0, save_through=0):
    d = json.loads((HERE / 'profile.json').read_text())
    d['simOptions'] = dict(iterations=n, randomSeed=seed, debug=debug, saveAllValues=True)
    env = d['encounter']
    env['duration'] = sec
    if elemental:
        env['targets'][0]['mobType'] = 'MobTypeElemental'
    env['targets'] *= targets
    p = d['raid']['parties'][0]['players'][0]
    assert p['race'] == 'RaceHuman' and p['talentsString'] == '00530200103-3-50042201251312051'
    assert targets in (1, 2, 3, 4, 5) and sec >= 6 and mode in ('advisor', 'mana', 'hold', 'refill', 'purge')
    c = p['consumables'] = dict(flaskId=13512, foodId=13935, mhImbueId=20750,
                                  elixirIds=[13454, 250337, 250341, 9264])
    if kit == 'bare':
        c['elixirIds'] = []
    elif kit == 'wisdom':
        c['flaskId'] = 13511
    elif kit in ('whale', 'sages'):
        c['elixirIds'][1] = 250348 if kit == 'whale' else 250338
    elif kit.startswith('no'):
        c['elixirIds'].remove(int(kit[2:]))
    elif kit != 'plan':
        raise ValueError(kit)

    prep, rows = [], []
    p['rotation'] = dict(type='TypeAPL', prepullActions=prep, priorityList=rows)

    def item(i, *conditions):
        rows.append(dict(notes='advisor', action=dict(castSpell=dict(spellId=dict(itemId=i)),
                                                       condition={'and': {'vals': conditions}})))

    def deficit(amount):
        return cmp({'math': dict(op='OpSub', lhs={'maxMana': {}}, rhs={'currentMana': {}})}, 'Ge', amount)

    def after(t):
        return cmp({'currentTime': {}}, 'Ge', f'{t}s')

    plentiful = cmp({'currentManaPercent': {}}, 'Ge', '60%')
    low = cmp({'currentManaPercent': {}}, 'Lt', '60%')
    restore = cmp({'currentManaPercent': {}}, 'Lt', '15%') if sec <= save_through else val('true')
    safe = cmp({'currentHealthPercent': {}}, 'Gt', '35%')
    if mode != 'hold':
        c['resourcePotId'] = 13444
        gate = val('true') if mode == 'mana' else low
        if mode == 'refill':
            gate = {'or': {'vals': [low, after(120)]}}
        item(13444, deficit(mana_deficit), gate, safe, restore)
        if mode == 'purge':
            assert elemental
            c['potions'] = [250954]
            item(250954, after(1), plentiful, safe,
                 {'not': {'val': {'auraIsActive': {'auraId': {'spellId': 1252558}}}}})
        if mode != 'mana':
            c['offensivePotId'] = 250937
            item(250937, after(delay), plentiful, safe,
                 cmp({'currentTime': {}}, 'Lt', '120s') if mode == 'refill' else val('true'))
    if rune_from is not None:
        c['conjuredId'] = 20520
        item(20520, deficit(rune_deficit), after(rune_after), restore,
             cmp({'currentHealthPercent': {}}, 'Ge', '70%'), cmp({'currentHealth': {}}, 'Ge', 2500),
             low if sec < rune_from else val('true'))
    if dynamite:
        c['explosiveId'] = 260814
        assert targets > 1
        item(260814, after(dynamite))
    # Keep a first advisor marker even in empty-inventory controls.
    rows.insert(0, dict(notes='advisor', action=dict(wait={'duration': val('1ms')},
                                                    condition=cmp({'currentTime': {}}, 'Lt', '0s'))))

    def action(name, target=None):
        data = dict(spellId=dict(spellId=SPELL[name]))
        if target is not None:
            data['target'] = dict(type='Target', index=target)
        if name == 'mind_flay':
            return dict(channelSpell=dict(**data, interruptIf=val('false')))
        a = dict(castSpell=data)
        if name == 'shadowform':
            a['condition'] = {'not': {'val': {'auraIsActive': {'auraId': data['spellId']}}}}
        return a

    for line, at in zip(LINES[:3], ('-4.5s', '-3s', '-1.5s')):
        prep.append(dict(action=action(line.split(',')[0]), doAtValue=val(at)))
    # Human, no healthstones, healing potions, defensive trinkets or enemy casts.
    shield = action(LINES[3].split(',')[0])
    shield['castSpell']['target'] = {'type': 'Self'}
    rows.append(dict(notes='shield', action=shield))
    rows.append(dict(notes='shadowform', action=action(LINES[10].split(',')[0])))
    rows.append(dict(notes='pull', action=dict(wait=dict(duration=val('1ms')))))
    for name in STEPS:
        rows.append(dict(notes='opener', action=action(name)))
    for line in LINES[-2:]:
        name = line.split(',')[0]
        if 'other_target=1' in line:
            for i in range(1, min(3, targets)):
                rows.append(dict(notes='finish', action=action(name, i)))
        else:
            rows.append(dict(notes='finish', action=action(name)))
    for line in LINES[14:-2]:
        name = line.split(',')[0]
        if 'other_target=1' in line:
            for i in range(1, min(3, targets)):
                rows.append(dict(notes='spread', action=action(name, i)))
        elif name != 'smite':  # Mind Flay known, missing casts fail the row-count guard.
            rows.append(dict(notes='default', action=action(name)))
    return d


if __name__ == '__main__':
    build()
