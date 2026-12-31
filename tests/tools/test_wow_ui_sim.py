"""Exercise the packaged-addon test runner without a WoW installation."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import zipfile


ROOT = Path(__file__).resolve().parents[2]


class WowUiSim(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.archive = self.root / "addon.zip"
        with zipfile.ZipFile(self.archive, "w") as archive:
            archive.writestr("Rekili/Rekili.toc", "embeds.xml\nRekili.lua\n")
            for name in ("Rekili_JasnahMage", "Rekili_Priest"):
                archive.writestr(f"{name}/{name}.toc", "")
        self.sim = self.root / "fake simulator"
        self.sim.write_text("""#!/bin/sh
set -eu
addons=$2
while [ "$1" != "--class" ]; do shift; done
echo "Running $2"
count=$(grep -h '^test(' "$addons/$4/tests/"*.lua | wc -l | tr -d ' ')
echo "Loaded with Lua errors during loading: 0"
if [ "$2" = Mage ]; then
    case "$CASE" in
        crash) exit 3 ;;
        lua) echo "Lua error: [OnUpdate] interrupted" >&2 ;;
        load) echo "Failed during loading: 1" ;;
        missing) count=$((count - 1)) ;;
        failed) echo "$count tests, $((count - 1)) passed, 1 failed"; exit 0 ;;
    esac
fi
echo "$count tests, $count passed, 0 failed"
""")
        self.sim.chmod(0o755)

    def run_case(self, case):
        result = subprocess.run(
            ["sh", "scripts/test_wow_ui_sim.sh", self.archive, self.sim],
            cwd=ROOT, env=dict(os.environ, CASE=case), capture_output=True, text=True,
        )
        self.assertIn("Running Mage", result.stdout, result.stderr)
        self.assertIn("Running Priest", result.stdout, result.stderr)
        return result

    def test_both_suites_pass(self):
        result = self.run_case("clean")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_first_suite_failure_is_reported_after_both_suites(self):
        for case in ("crash", "lua", "load", "missing", "failed"):
            with self.subTest(case=case):
                self.assertNotEqual(self.run_case(case).returncode, 0)
