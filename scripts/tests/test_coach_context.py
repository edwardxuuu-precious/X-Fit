import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
CTX_SCRIPT = ROOT / "scripts/xfit-coach-context.py"
spec = importlib.util.spec_from_file_location("coach_ctx", CTX_SCRIPT)
ctx_mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ctx_mod)

base_spec = importlib.util.spec_from_file_location("base_tests", ROOT / "scripts/tests/test_active_baselines_export.py")
base_tests = importlib.util.module_from_spec(base_spec)
base_spec.loader.exec_module(base_tests)


class CoachContextBundlerTests(unittest.TestCase):
    def test_cache_miss_then_hit_and_invalidation_on_store_or_wal_change(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db_path = tmp_path / "default.store"
            cache_dir = tmp_path / "cache"
            base_tests.ActiveBaselinesExportTests().build_sample_sqlite(db_path)
            before_bytes = db_path.read_bytes()

            # 1. Cold run -> cache miss, within_window_only excludes 2026-09-01 old exercise
            b1 = ctx_mod.build_coach_context(
                "sqlite_store", db_path, cache_dir=cache_dir, within_window_only=True
            )
            self.assertFalse(b1["cache"]["hit"])
            self.assertEqual(b1["latestCompletedTrainingDay"], "2026-11-30")
            self.assertEqual(b1["baselinesContext"]["summary"]["totalExercises"], 1)
            self.assertEqual(len(b1["notesContext"]["pendingNotes"]), 1)
            self.assertEqual(len(b1["recentExposure"]), 1)
            self.assertEqual(db_path.read_bytes(), before_bytes)

            # 2. Second run with identical store -> cache hit
            b2 = ctx_mod.build_coach_context(
                "sqlite_store", db_path, cache_dir=cache_dir, within_window_only=True
            )
            self.assertTrue(b2["cache"]["hit"])
            self.assertEqual(b2["cache"]["fingerprint"], b1["cache"]["fingerprint"])

            # 3. Volatile SQLite -shm touch must NOT invalidate cache
            shm_path = Path(str(db_path) + "-shm")
            shm_path.write_bytes(b"volatile-shm-1")
            b_shm = ctx_mod.build_coach_context(
                "sqlite_store", db_path, cache_dir=cache_dir, within_window_only=True
            )
            self.assertTrue(b_shm["cache"]["hit"])
            self.assertEqual(b_shm["cache"]["fingerprint"], b1["cache"]["fingerprint"])
            shm_path.unlink()

            # 4. Simulated WAL sidecar change invalidates fingerprint automatically
            wal_path = Path(str(db_path) + "-wal")
            wal_path.write_bytes(b"simulated-wal-frame-1")
            b3 = ctx_mod.build_coach_context(
                "sqlite_store", db_path, cache_dir=cache_dir, within_window_only=True
            )
            self.assertFalse(b3["cache"]["hit"])
            self.assertNotEqual(b3["cache"]["fingerprint"], b1["cache"]["fingerprint"])
            wal_path.unlink()

            # 5. --no-cache forces recomputation
            b4 = ctx_mod.build_coach_context(
                "sqlite_store", db_path, cache_dir=cache_dir, within_window_only=True, use_cache=False
            )
            self.assertFalse(b4["cache"]["hit"])

    def test_cli_markdown_output_muscle_group_filter_and_json_bundle(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db_path = tmp_path / "default.store"
            cache_dir = tmp_path / "cache"
            json_out = tmp_path / "context-bundle.json"
            base_tests.ActiveBaselinesExportTests().build_sample_sqlite(db_path)

            proc = subprocess.run(
                [
                    sys.executable,
                    str(CTX_SCRIPT),
                    "--store",
                    str(db_path),
                    "--muscle-group",
                    "胸部",
                    "--cache-dir",
                    str(cache_dir),
                    "--json-output",
                    str(json_out),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("Smith Bench Press", proc.stdout)
            self.assertIn("下次起始量可以加2.5kg", proc.stdout)
            self.assertNotIn("旧哑铃动作", proc.stdout)
            saved = json.loads(json_out.read_text(encoding="utf-8"))
            self.assertEqual(saved["baselinesContext"]["summary"]["totalExercises"], 1)


if __name__ == "__main__":
    unittest.main()
