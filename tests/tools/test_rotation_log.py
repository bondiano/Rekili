"""Offline checks for the per-character recommendation history and the optional combat-log join."""

import csv
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

TOOLS = Path(__file__).resolve().parents[2] / "tools"
sys.path.insert(0, str(TOOLS))
import rotation_log as log  # noqa: E402


def event(seq, kind, **values):
    row = dict.fromkeys(log.FIELDS, "")
    row.update(seq=seq, event=kind, ms=str(1000 + seq), wall="20261223212824")
    row.update(values)
    return row


def success():
    fields = ["0"] * 31
    fields[0:4] = ["SPELL_CAST_SUCCESS", "Player-1", '"Test, Player"', "0x511"]
    fields[9], fields[12] = "1239700", fields[1]
    fields[23:26] = ["3499", "7293", "182"]
    return '12/23/2026 21:28:24.2827+07:00  ' + ",".join(fields) + "\n"


class History(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.saved = Path(tmp.name) / "Rekili.lua"
        self.combat = Path(tmp.name) / "WoWCombatLog.txt"

    def save(self, *rows):
        # Serialized ring slots are not in sequence order. Ignore similar text from other globals.
        records = ['"RK1|' + "|".join(str(row[k]) for k in log.FIELDS) + '",' for row in rows]
        self.saved.write_text(
            'Other = { ["rows"] = { "RK1|wrong" } }\n'
            'RekiliRotationLog = {\n ["enabled"] = true,\n ["rows"] = {\n' +
            "\n".join(records) + '\n },\n ["schema"] = 1,\n}\n'
            'More = { "RK1|other" }\nerror("must never execute")\n', encoding="utf-8-sig",
        )

    def run_cli(self, *args):
        process = subprocess.run([sys.executable, "-I", TOOLS / "rotation_log.py", self.saved, *args],
                                 check=True, capture_output=True, text=True)
        return list(csv.DictReader(process.stdout.splitlines()))

    def test_nested_decision_details_can_precede_the_flat_event_array(self):
        self.save(event(1, "SHOW"), event(2, "QUEUE"), event(3, "MARK"))
        text = self.saved.read_text(encoding="utf-8-sig")
        self.saved.write_text(text.replace('["enabled"]', '["details"] = { { ["condition"] = "}" } }, ["enabled"]'))
        self.assertEqual([row["event"] for row in log.read_events(self.saved)], ["SHOW", "QUEUE", "MARK"])

    def test_sent_freezes_the_display_before_success_even_with_overlapping_attempts(self):
        self.save(
            event(5, "SUCCESS", cast="a", spell="1239700", mana="3499"),
            event(6, "FAILED", cast="b", spell="133"),
            event(1, "SHOW", display="Primary", spell="1239700", action="arcane_blast", cost="364"),
            event(2, "SENT", cast="a", spell="1239700", estimate="3500", auras="400573=1@10500,12536=?"),
            event(3, "SHOW", display="Primary", spell="10151", action="fireball"),
            event(4, "SENT", cast="b", spell="133"),
        )
        self.combat.write_text(success())
        first, second = self.run_cli("--combat-log", self.combat)
        self.assertEqual((first["match"], first["action"], first["cost"]), ("yes", "arcane_blast", "364"))
        self.assertEqual((first["mana"], first["estimate"], first["auras"]), ("", "3500", "400573=1@10500,12536=?"))
        self.assertEqual((first["success_mana"], first["combat_mana"], first["combat_max"],
                          first["combat_nominal_cost"]), ("3499", "3499", "7293", "182"))
        self.assertEqual((second["match"], second["outcome"], second["combat_time"]), ("no", "FAILED", ""))
        self.assertEqual([r["seq"] for r in self.run_cli("--events")], list("123456"))

    def test_hiding_reload_and_lost_rows_invalidate_stale_buttons(self):
        for boundary in ([event(2, "WORLD")], [event(2, "HIDE", display="Primary")], []):
            rows = [event(1, "SHOW", display="Primary", spell="133"), *boundary, event(3, "START", spell="133")]
            self.assertNotIn("recommended_spell", log.cast_rows(rows, "Primary")[0])

    def test_end_preserves_the_visible_button_but_item_and_spell_ids_are_not_comparable(self):
        rows = [
            event(1, "SHOW", display="Primary", spell="-8008", action="mana_gem"),
            event(2, "END"),
            event(3, "SENT", spell="10058"),
            event(4, "SHOW", display="Primary", spell="133", due="1300"),
            event(5, "SHOW", display="Primary", spell="133", due="2100"),
            event(6, "START", spell="133"),
        ]
        gem, fireball = log.cast_rows(rows, "Primary")
        self.assertEqual(gem["action"], "mana_gem")
        self.assertNotIn("match", gem)
        self.assertEqual((fireball["due"], fireball["match"]), ("2100", "yes"))

    def test_channels_preserve_first_display_and_unlinked_success_has_no_inferred_match(self):
        rows = [
            event(1, "SHOW", display="AOE", spell="10212"),
            event(2, "SHOW", display="Primary", spell="1239700"),
            event(3, "SENT", cast="1", spell="10212"),
            event(4, "SUCCESS", cast="1", spell="10212"),
            event(5, "CHANNEL_START", cast="1", spell="10212"),
            event(6, "CHANNEL_STOP", cast="1", spell="10212"),
            event(7, "SENT", spell="10212"),
            event(8, "SUCCESS", spell="10212"),
        ]
        first, attempt, success_only = log.cast_rows(rows, "AOE")
        self.assertEqual((first["match"], first["outcome"]), ("yes", "SUCCESS"))
        self.assertEqual(attempt["outcome"], "unknown")
        self.assertNotIn("match", success_only)
        self.assertEqual(log.cast_rows(rows, "Primary")[0]["match"], "no")

    def test_ambiguous_other_player_and_out_of_time_events_are_unmatched(self):
        rows = [event(1, "SUCCESS", spell="1239700")]
        line = success()
        for text in (line + line, line.replace("0x511", "0x512"), line.replace("24.2827", "25.2827"),
                     line.replace("1239700", "133"), line.replace("Player-1", "Pet-1")):
            casts = log.cast_rows(rows, "Primary")
            self.combat.write_text(text)
            log.add_combat(casts, self.combat)
            self.assertNotIn("combat_mana", casts[0])
        self.combat.write_text(line)
        casts = log.cast_rows(rows + [event(2, "SUCCESS", spell="1239700")], "Primary")
        log.add_combat(casts, self.combat)
        self.assertTrue(all("combat_mana" not in row for row in casts))

    def test_missing_and_unknown_data_fail_clearly(self):
        self.saved.write_text('RekiliDB = { ["rows"] = { "RK1|other" } }\n')
        with self.assertRaisesRegex(ValueError, "missing"):
            log.read_events(self.saved)
        self.saved.write_text('RekiliRotationLog = { ["rows"] = { "RK2|future" } }\n')
        with self.assertRaisesRegex(ValueError, "Unsupported"):
            log.read_events(self.saved)
