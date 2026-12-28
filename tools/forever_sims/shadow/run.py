"""Replicated comparisons. Each cohort reuses seeds across policies, never across phases."""
import argparse
import concurrent.futures
import csv
import gzip
import json
import math
import os
import statistics
import subprocess
import threading
import time

from model import OUT, request

# (iterations per cell, first seed)
PHASES = {
    'screen': (192, 493201),
    'boundary': (512, 530411),
    'savings': (1500, 803013),
    'timing': (256, 902277),
    'holdout': (3000, 7702177),
    'inventory': (1000, 6103281),
}

LENGTHS = (45, 60, 90, 150, 240, 360)
KITS = ('bare', 'whale', 'sages', 'wisdom', 'no13454', 'no250337', 'no250341', 'no9264')
POLICIES = {
    'base': {}, 'mana': dict(mode='mana'), 'noPotion': dict(mode='hold'),
    'refill': dict(mode='refill'), 'earlyRune': dict(rune_from=0), 'lowRune': dict(rune_from=999),
    'noRune': dict(rune_from=None), 'rune1150': dict(rune_deficit=1150, rune_from=0),
    'rune30': dict(rune_from=0, rune_after=30), 'mana1500': dict(mode='mana', mana_deficit=1500),
    **{f'delay{t}': dict(delay=t) for t in (0, 1, 3, 5, 7, 8, 10, 12, 15, 20)},
    **{k: dict(kit=k) for k in KITS},
}


def cases(phase):
    if phase == 'screen':
        for count in (1, 3):
            for sec in LENGTHS:
                for name, options in POLICIES.items():
                    yield count, sec, name, options
                if count == 3:
                    yield count, sec, 'dynamite', dict(dynamite=1)
                else:
                    yield count, sec, 'elemental', dict(elemental=True)
                    yield count, sec, 'purge', dict(elemental=True, mode='purge')
    elif phase == 'savings':
        for count in (1, 2, 3):
            for sec in (45, 60, 75, 89, 90, 91, 105, 119, 120, 121, 135, 150, 165, 180):
                yield count, sec, 'base', {}
                yield count, sec, 'save', dict(save_through=sec)
    elif phase == 'timing':
        for count in (2, 3):
            for sec in LENGTHS:
                yield count, sec, 'base', {}
                for delay in (1, 6, 8, 10, 12, 15, 20, 25, 30, 45, 61):
                    yield count, sec, f'dyn{delay}', dict(dynamite=delay)
                for delay in (8, 9, 10, 11, 12):
                    yield count, sec, f'delay{delay}', dict(delay=delay)
    elif phase == 'holdout':
        # Recheck the proposed 120s conservation limit on new RNG streams.
        # The 121s arm deliberately tests extending the policy one more second.
        for count in (1, 2, 3):
            for sec in (45, 60, 90, 119, 120, 121, 150):
                yield count, sec, 'base', {}
                yield count, sec, 'save', dict(save_through=sec)
    elif phase == 'inventory':
        for count in (1, 3):
            for sec in (90, 120):
                kits = {'base': {}, 'bare': dict(kit='bare'), 'manaOnly': dict(mode='mana'),
                        'missingPotion': dict(mode='hold'), 'noRune': dict(rune_from=None),
                        'elemental': dict(mode='purge', elemental=True)}
                if count > 1:
                    kits['dynamite'] = dict(dynamite=1)
                for name, options in kits.items():
                    yield count, sec, name, options
                    yield count, sec, name + '-save', dict(**options, save_through=120)
    elif phase == 'boundary':
        for count in (1, 3):
            for sec in (120, 135, 150, 165, 180, 190, 194, 195, 196, 200, 210, 225, 240, 270, 300, 330, 360):
                for name in ('base', 'earlyRune' if sec < 195 else 'lowRune', 'mana', 'refill'):
                    yield count, sec, name, POLICIES[name]
    else:
        raise ValueError(phase)


workers = threading.local()
processes = []


def trial(task):
    count, sec, name, options, n, seed = task
    body = request(sec, targets=count, n=n, seed=seed, **options)
    if not hasattr(workers, 'proc'):
        workers.proc = subprocess.Popen([OUT / 'shadow'], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        env={**os.environ, 'GOMAXPROCS': '1'})
        processes.append(workers.proc)
    proc = workers.proc
    proc.stdin.write(json.dumps(body).encode() + b'\n')
    proc.stdin.flush()
    result = json.loads(proc.stdout.readline())
    if result.get('error'):
        raise RuntimeError(task, result['error']['message'][:400])
    a = result['raidMetrics']['parties'][0]['players'][0]
    values = a['dps']['allValues']
    assert len(values) == n and min(values) > 0 and abs(statistics.mean(values) - a['dps']['avg']) < 1e-5
    uses = {}
    for action in a['actions']:
        ident = action['id']
        if not ident.get('tag'):
            key = ident.get('itemId') or ident.get('spellId')
            if key in (13444, 250937, 250954, 20520, 260814, 10901, 10894, 18807):
                uses[str(key)] = sum(t['casts'] for t in action['targets']) / n
    assert sum(uses.get(str(i), 0) for i in (13444, 250937, 250954)) <= math.ceil(sec / 120) + 1e-8
    return dict(targets=count, sec=sec, name=name, n=n, seed=seed, options=options, uses=uses,
                dps=a['dps']['avg'], oom=a['secondsOomAvg'], values=values)


def run(phase, n, seed):
    start = time.monotonic()
    jobs = [(*x, n, seed) for x in cases(phase)]
    with concurrent.futures.ThreadPoolExecutor(int(os.getenv('JOBS', '3'))) as pool, \
            gzip.open(OUT / f'{phase}.jsonl.gz', 'wt') as raw, (OUT / f'{phase}.csv').open('w') as f:
        writer = csv.writer(f)
        writer.writerow('targets sec strategy n seed dps delta half95 oom blast mana rune shield pain flay purge dynamite'.split())
        for i, row in enumerate(pool.map(trial, jobs)):
            raw.write(json.dumps(row, separators=(',', ':')) + '\n')
            if row['name'] == 'base' or (phase == 'inventory' and not row['name'].endswith('-save')):
                base = row
            assert (row['sec'], row['targets']) == (base['sec'], base['targets'])
            diff = [x - y for x, y in zip(row['values'], base['values'])]
            writer.writerow([row['targets'], row['sec'], row['name'], n, seed,
                             *(round(v, 5) for v in (row['dps'], statistics.mean(diff),
                               1.96 * statistics.stdev(diff) / math.sqrt(n), row['oom'])),
                             *(row['uses'].get(str(j), 0) for j in
                               (250937, 13444, 20520, 10901, 10894, 18807, 250954, 260814))])
            if i % 25 == 0:
                f.flush()
                print(i + 1, '/', len(jobs), round(time.monotonic() - start, 1), flush=True)
    print(phase, len(jobs), len(jobs)*n, 'iterations', round(time.monotonic() - start, 1), flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('phases', nargs='+', choices=PHASES)
    args = parser.parse_args()
    try:
        for phase in args.phases:
            run(phase, *PHASES[phase])
    finally:
        for p in processes:
            p.stdin.close()
            p.stdout.close()
            if p.wait() != 0:
                raise RuntimeError('Shadow simulation worker failed')
