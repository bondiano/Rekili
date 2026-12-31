"""vendor.lock pins the two embedded libraries by name, folder and repository, each at a release tag (lib-repo-setup R4-6)."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "tools"))
import vendor_libs as vendor  # noqa: E402


class VendorLock(unittest.TestCase):
    def test_entries(self):
        with open(os.path.join(ROOT, "vendor.lock"), encoding="utf-8") as f:
            libs = json.load(f)["libraries"]
        self.assertEqual(
            [(e["name"], e["path"], e["repository"]) for e in libs],
            [
                ("LibHiddenValues", "src/LibHiddenValues", "https://github.com/zmsl/LibHiddenValues"),
                ("LibTimeToDie", "src/LibTimeToDie", "https://github.com/zmsl/LibTimeToDie"),
            ],
        )
        for e in libs:
            self.assertRegex(e["tag"], r"\Av\d+\.\d+\.\d+\Z")
            self.assertRegex(e["sha"], r"\A[0-9a-f]{40}\Z")


class ForeverSnapshot(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.upstream = self.root / "upstream"
        self.local = self.root / "local"
        self.upstream.mkdir()
        (self.upstream / "src/Lib").mkdir(parents=True)
        (self.upstream / "src/Lib/Lib.lua").write_text("return 1\n")
        self.entry = dict(name="Lib", path="src/Lib", tag="v1.0.0", sha="a" * 40, repository="example",
                          digest=vendor.digest(vendor.files(self.upstream / "src/Lib")))
        (self.upstream / "vendor.lock").write_text(json.dumps({"libraries": [self.entry]}))
        self.git("init", "-q", "-b", "forever")
        self.commit()
        self.git("clone", "-q", ".", str(self.local))

    def git(self, *args):
        subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                        "-c", "commit.gpgsign=false", *args], cwd=self.upstream, check=True)

    def commit(self):
        self.git("add", "src", "vendor.lock")
        self.git("commit", "-qm", "snapshot")

    def verify(self):
        with patch.object(vendor, "FOREVER_REPO", str(self.upstream)):
            return vendor.main(["--forever", "--root", str(self.local)])

    def test_exact_match_and_uncommitted_local_change(self):
        self.assertEqual(self.verify(), 0)
        (self.local / "src/Lib/Lib.lua").write_text("return 2\n")
        self.assertEqual(self.verify(), 1)

    def test_changed_upstream_tree_with_identical_lock(self):
        (self.upstream / "src/Lib/Lib.lua").write_text("return 2\n")
        self.commit()
        self.assertEqual(self.verify(), 1)

    def test_changed_pin_with_identical_tree(self):
        self.entry["sha"] = "b" * 40
        (self.upstream / "vendor.lock").write_text(json.dumps({"libraries": [self.entry]}))
        self.commit()
        self.assertEqual(self.verify(), 1)


if __name__ == "__main__":
    unittest.main()
