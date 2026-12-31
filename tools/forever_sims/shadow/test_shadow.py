"""Integration tests against confirmed casts in the real WoWSims log."""
import json
import re
import subprocess
import unittest

from model import OUT, SRC, read_apl, request, val

CAST = re.compile(r'^\[([\d.\-]+)\].*?Casting \{(Spell|Item)ID: (\d+)\}', re.M)
OPEN = [10942, 10947, 10894, 19280, 1309636, 15286, 10947]


def setup_spell(stamp, sid):
    return dict(doAtValue=val(stamp), action=dict(castSpell=dict(spellId=dict(spellId=sid))))


class Shadow(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.proc = subprocess.Popen([OUT / 'shadow'], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        cls.traces = OUT / 'traces'
        cls.traces.mkdir(exist_ok=True)

    @classmethod
    def tearDownClass(cls):
        cls.proc.stdin.close()
        cls.proc.stdout.close()
        assert cls.proc.wait() == 0

    def trace(self, body):
        self.proc.stdin.write(json.dumps(body).encode() + b'\n')
        self.proc.stdin.flush()
        result = json.loads(self.proc.stdout.readline())
        self.assertFalse(result.get('error'))
        log = result['logs']
        self.spells = [(float(t), int(s)) for t, k, s in CAST.findall(log) if k == 'Spell']
        self.items = [(float(t), int(s)) for t, k, s in CAST.findall(log) if k == 'Item']
        self.ids = [s for _, s in self.spells]
        lines = [x for x in log.splitlines() if 'Casting {' in x or 'Completed cast {' in x
                 or 'Aura gained: {SpellID: 10894}' in x or '10894} Miss' in x
                 or '18807} tick' in x or 'Spent ' in x and ' health ' in x]
        (self.traces / (self._testMethodName + '.log')).write_text('\n'.join(lines) + '\n')
        return log

    def test_single(self):
        log = self.trace(request(45, seed=1, debug=True))
        self.assertEqual(self.ids[:9], OPEN + [18807, 18807])
        self.assertEqual(self.items, [(6, 250937)])
        channel = log.split('Casting {SpellID: 18807}')[1]
        self.assertEqual(channel.count('{SpellID: 18807} tick'), 3)

    def test_group(self):
        log = self.trace(request(45, targets=3, seed=1, debug=True))
        self.assertEqual(self.ids[:10], OPEN + [10894, 10894, 18807])
        self.assertEqual(re.findall(r'\[Target (\d)\] Aura gained: \{SpellID: 10894\}', log)[:3], ['1', '2', '3'])

    def test_spread_refresh(self):
        log = self.trace(request(60, targets=5, seed=1, debug=True))
        targets = re.findall(r'\[Target (\d)\] Aura gained: \{SpellID: 10894\}', log)
        self.assertEqual(set(targets), {'1', '2', '3'})
        self.assertGreaterEqual(targets.count('2'), 2)
        self.assertGreaterEqual(targets.count('3'), 2)
        short = self.trace(request(12, targets=3, seed=1, debug=True))
        self.assertNotIn('[Target 2] Aura gained: {SpellID: 10894}', short)

    def test_miss(self):
        log = self.trace(request(45, targets=3, seed=12, debug=True))
        self.assertIn('[Target 1] {SpellID: 10894} Miss', log)
        self.assertEqual(self.ids[:9], OPEN + [10894, 10894])
        self.assertIn('[7.50] [Target 1] Aura gained: {SpellID: 10894}', log)
        self.assertIn('[9.00] [Target 2] Aura gained: {SpellID: 10894}', log)

    def test_form(self):
        d = request(45, seed=1, debug=True)
        d['raid']['parties'][0]['players'][0]['dpsPriest']['options']['classOptions']['preShadowform'] = False
        self.trace(d)
        self.assertEqual(self.ids[:8], [15473] + OPEN)

    def test_wait(self):
        d = request(45, seed=1, debug=True)
        player = d['raid']['parties'][0]['players'][0]
        player['talentsString'] = player['talentsString'].replace('500422', '500022')
        self.trace(d)
        self.assertEqual(self.ids[:7], OPEN)
        self.assertEqual(self.spells[6], (8, 10947))

    def test_close(self):
        d = request(45, seed=1, debug=True)
        prep = d['raid']['parties'][0]['players'][0]['rotation']['prepullActions']
        prep.insert(0, setup_spell('-20s', 19280))
        self.trace(d)
        self.assertEqual(self.ids[1:6], [10942, 10947, 10894, 1309636, 15286])

    def test_gcd(self):
        d = request(45, seed=1, debug=True)
        prep = d['raid']['parties'][0]['players'][0]['rotation']['prepullActions']
        prep.insert(0, setup_spell('-22.5s', 19280))
        self.trace(d)
        self.assertEqual(self.ids[1:8], OPEN)

    def test_timeout(self):
        d = request(45, seed=1, debug=True)
        prep = d['raid']['parties'][0]['players'][0]['rotation']['prepullActions']
        prep[:] = [setup_spell('-2s', 1309636)]
        self.trace(d)
        self.assertEqual(self.spells[3], (15, 10947))

    def test_resources(self):
        self.trace(request(360, debug=True))
        pots = [t for t, i in self.items if i in (250937, 13444)]
        self.assertEqual([i for _, i in self.items], [250937, 20520, 250937, 20520, 13444, 20520])
        self.assertTrue(all(b - a >= 120 for a, b in zip(pots, pots[1:])))

    def test_shield(self):
        log = self.trace(request(360, debug=True, seed=9))
        self.assertIn(10901, self.ids)
        self.assertIn('Spent 500.000 mana from {SpellID: 10901}', log)

    def test_saving(self):
        self.trace(request(120, debug=True, save_through=120))
        self.assertEqual(self.items, [(6, 250937)])

    def test_elemental(self):
        self.trace(request(360, debug=True, seed=1, mode='purge', elemental=True))
        self.assertEqual([i for _, i in self.items if i != 20520], [250954, 250937, 13444])

    def test_pack_guard(self):
        from unittest.mock import Mock
        changed = Mock()
        changed.read_text.return_value = SRC.read_text().replace('mode=wait', 'mode=skip')
        with self.assertRaises(ValueError):
            read_apl(changed)


if __name__ == '__main__':
    unittest.main()
