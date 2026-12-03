"""Behavior tests for project organization and anti-bloat retention guardrails."""
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]


def load_module(name: str, rel_path: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / rel_path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class CleanupGuardrailsTests(unittest.TestCase):
    def test_prune_old_snapshots_keeps_newest_and_never_deletes_pinned_fixture(self):
        mod = load_module("xfit_refresh", "scripts/xfit-refresh-simulator-from-phone.py")
        self.assertIn("20261201-114203", mod.PINNED_SNAPSHOTS)

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in [
                "20261130-122250",
                "20261201-114203",  # pinned unit-test fixture
                "20261202-080102",
                "20261203-124218",
                "20261204-090000",
                "notes-readme",     # non-timestamp dir must be ignored
            ]:
                (root / name).mkdir()

            pruned = mod.prune_old_snapshots(root, keep=2)
            self.assertEqual(pruned, ["20261202-080102", "20261130-122250"])
            remaining = sorted(p.name for p in root.iterdir())
            self.assertEqual(
                remaining,
                ["20261201-114203", "20261203-124218", "20261204-090000", "notes-readme"],
            )
            # Idempotent second run deletes nothing
            self.assertEqual(mod.prune_old_snapshots(root, keep=2), [])

    def test_requirements_index_generator_parses_statuses_and_sorts_newest_first(self):
        mod = load_module("xfit_req_index", "scripts/xfit-generate-requirements-index.py")
        with tempfile.TemporaryDirectory() as tmp:
            req_dir = Path(tmp) / "requirements"
            (req_dir / "2026-12-01").mkdir(parents=True)
            (req_dir / "2026-12-03").mkdir(parents=True)
            (req_dir / "2026-12-01/100000_old.md").write_text(
                "# 需求：旧需求\n\n- 需求 ID：`REQ-20261201-100000`\n- 状态：`已验收`（备注）\n",
                encoding="utf-8",
            )
            (req_dir / "2026-12-03/120000_new.md").write_text(
                "# 需求：新需求\n\n- 需求 ID：`REQ-20261203-120000`\n- 状态：`真机待验收`\n",
                encoding="utf-8",
            )
            out_path = req_dir / "INDEX.md"
            summary = mod.generate_index(req_dir, out_path)
            self.assertEqual(summary["total"], 2)
            self.assertEqual(summary["active"], 1)
            text = out_path.read_text(encoding="utf-8")
            self.assertIn("`REQ-20261203-120000`", text)
            self.assertIn("已验收 `1`", text)
            self.assertNotIn("（备注）", text)

    def test_stage_validation_script_syntax_and_retention_flags_documented(self):
        script = ROOT / "scripts/xfit-stage-validation.sh"
        syntax = subprocess.run(["bash", "-n", str(script)], capture_output=True, text=True)
        self.assertEqual(syntax.returncode, 0, syntax.stderr)
        help_res = subprocess.run([str(script), "help"], capture_output=True, text=True)
        self.assertEqual(help_res.returncode, 0, help_res.stderr)
        self.assertIn("XFIT_KEEP_TMP_DERIVED", help_res.stdout)
        self.assertIn("XFIT_PRUNE_PASSING_XCRESULT", help_res.stdout)


if __name__ == "__main__":
    unittest.main()
