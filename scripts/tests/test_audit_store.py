from __future__ import annotations

import importlib.util
import json
import os
import sqlite3
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
AUDIT_SCRIPT = REPO_ROOT / "scripts" / "xfit-audit-store.py"
STAGE_SCRIPT = REPO_ROOT / "scripts" / "xfit-stage-validation.sh"

spec = importlib.util.spec_from_file_location("xfit_audit_store", AUDIT_SCRIPT)
audit_mod = importlib.util.module_from_spec(spec)
assert spec and spec.loader
spec.loader.exec_module(audit_mod)


EXTRA_ENTITY_TABLES = [
    "ZDAILYBODYCHECKIN",
    "ZEXERCISE",
    "ZFATLOSSPROGRAM",
    "ZHYDRATIONENTRY",
    "ZNUTRITIONTARGET",
    "ZPLANNEDMEAL",
    "ZPROGRAMDAILYLOG",
    "ZPROGRAMHEALTHRECORD",
    "ZPROGRAMTARGETREVISION",
    "ZPROGRAMWEEKLYREVIEW",
    "ZPROGRAMWORKOUTLINK",
    "ZRECIPEVERSION",
    "ZSEDENTARYSESSION",
    "ZTEMPLATEEXERCISE",
    "ZTRAININGCOACHRECORD",
    "ZWORKOUTTEMPLATE",
]
ALL_25_TABLES = sorted(list(audit_mod.CORE_TABLES) + EXTRA_ENTITY_TABLES)


def build_sample_store(
    root: Path,
    tables=ALL_25_TABLES,
    extra_wal_rows: bool = False,
    swap_core_id: bool = False,
    drop_non_core_row: bool = False,
    photo_bytes: bytes | None = b"fake-jpeg-data-v1",
) -> Path:
    support = root / "Library" / "Application Support"
    support.mkdir(parents=True, exist_ok=True)
    db_path = support / "default.store"

    conn = sqlite3.connect(str(db_path))
    conn.execute("PRAGMA journal_mode=WAL;")
    # CoreData metadata tables that MUST be excluded from entity-table counts
    conn.execute("CREATE TABLE Z_METADATA (Z_VERSION INTEGER);")
    conn.execute("CREATE TABLE Z_PRIMARYKEY (Z_ENT INTEGER);")
    conn.execute("CREATE TABLE Z_MODELCACHE (Z_CONTENT BLOB);")

    for table in tables:
        conn.execute(f'CREATE TABLE "{table}" (Z_PK INTEGER PRIMARY KEY, ZID BLOB);')
        if table == "ZWORKOUTSESSION":
            ids = [b"\x01" * 16, (b"\x99" * 16 if swap_core_id else b"\x02" * 16)]
            for idx, zid in enumerate(ids, start=1):
                conn.execute(f'INSERT INTO "{table}" (Z_PK, ZID) VALUES (?, ?);', (idx, zid))
        elif table == "ZEXERCISE":
            row_count = 1 if drop_non_core_row else 2
            for idx in range(1, row_count + 1):
                conn.execute(f'INSERT INTO "{table}" (Z_PK, ZID) VALUES (?, ?);', (idx, bytes([idx]) * 16))
        else:
            conn.execute(f'INSERT INTO "{table}" (Z_PK, ZID) VALUES (1, ?);', (b"\x10" * 16,))
    conn.commit()
    conn.execute("PRAGMA wal_checkpoint(TRUNCATE);")

    if extra_wal_rows:
        # Leave a committed row in WAL without checkpointing to prove WAL sidecar is read.
        conn.execute("PRAGMA wal_autocheckpoint=0;")
        conn.execute('INSERT INTO "ZSETLOG" (Z_PK, ZID) VALUES (2, ?);', (b"\x22" * 16,))
        conn.commit()
        # Keep WAL file populated before closing with PASSIVE? Closing checkpoints WAL,
        # so simulate an uncheckpointed snapshot by copying while connection is still open.
        snap_root = root.parent / (root.name + "_wal_live")
        shutil_copy = snap_root / "Library" / "Application Support"
        shutil_copy.mkdir(parents=True, exist_ok=True)
        for suffix in ("", "-wal", "-shm"):
            src = db_path.with_name(db_path.name + suffix)
            if src.exists():
                (shutil_copy / src.name).write_bytes(src.read_bytes())
        conn.close()
        if photo_bytes is not None:
            mp = snap_root / "MealPhotos"
            mp.mkdir(parents=True, exist_ok=True)
            (mp / "meal1.jpg").write_bytes(photo_bytes)
        return snap_root

    conn.close()
    if photo_bytes is not None:
        mp = root / "MealPhotos"
        mp.mkdir(parents=True, exist_ok=True)
        (mp / "meal1.jpg").write_bytes(photo_bytes)
    return root


class AuditStoreTests(unittest.TestCase):
    def test_happy_path_reads_all_25_tables_and_uncheckpointed_wal(self):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            pre_dir = build_sample_store(base / "pre")
            post_dir = build_sample_store(base / "post", extra_wal_rows=True)

            pre_audit = base / "audit-pre"
            post_audit = base / "audit-post"
            s_pre = audit_mod.audit_store(pre_dir, pre_audit)
            s_post = audit_mod.audit_store(post_dir, post_audit)

            self.assertEqual(s_pre["entity_table_count"], 25)
            self.assertEqual(s_post["entity_table_count"], 25)
            # WAL row in ZSETLOG must be observed (1 -> 2)
            self.assertEqual(s_pre["all_counts"]["ZSETLOG"], 1)
            self.assertEqual(s_post["all_counts"]["ZSETLOG"], 2)

            res = audit_mod.compare_audits(
                pre_audit,
                post_audit,
                base / "cmp.txt",
                base / "cmp.json",
            )
            self.assertTrue(res["conserved"])
            self.assertEqual(res["entity_tables_before"], 25)
            self.assertEqual(res["entity_tables_after"], 25)
            self.assertEqual(res["photos_before"], 1)
            self.assertEqual(res["photos_after"], 1)

    def test_rejects_fewer_than_25_entity_tables_preventing_vacuous_zero_match(self):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            small_dir = build_sample_store(base / "small", tables=list(audit_mod.CORE_TABLES))
            with self.assertRaisesRegex(RuntimeError, "业务数据表数量不足"):
                audit_mod.audit_store(small_dir, base / "audit-small", min_tables=25)

    def test_rejects_missing_core_table(self):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            # 25 tables total, but missing ZSETLOG (replaced by ZCUSTOMEXTRA)
            bad_tables = [t for t in ALL_25_TABLES if t != "ZSETLOG"] + ["ZCUSTOMEXTRA"]
            bad_dir = build_sample_store(base / "missing-core", tables=bad_tables)
            with self.assertRaisesRegex(RuntimeError, "核心数据表缺失：ZSETLOG"):
                audit_mod.audit_store(bad_dir, base / "audit-bad", min_tables=25)

    def test_rejects_non_core_table_row_decrease(self):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            pre_dir = build_sample_store(base / "pre")
            post_dir = build_sample_store(base / "post", drop_non_core_row=True)
            audit_mod.audit_store(pre_dir, base / "a-pre")
            audit_mod.audit_store(post_dir, base / "a-post")
            with self.assertRaisesRegex(RuntimeError, "ZEXERCISE decreased: 2 -> 1"):
                audit_mod.compare_audits(base / "a-pre", base / "a-post", base / "c.txt", base / "c.json")

    def test_rejects_core_table_swapped_zid_even_when_row_count_matches(self):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            pre_dir = build_sample_store(base / "pre")
            post_dir = build_sample_store(base / "post", swap_core_id=True)
            audit_mod.audit_store(pre_dir, base / "a-pre")
            audit_mod.audit_store(post_dir, base / "a-post")
            with self.assertRaisesRegex(RuntimeError, "ZWORKOUTSESSION has 1 missing original identifier"):
                audit_mod.compare_audits(base / "a-pre", base / "a-post", base / "c.txt", base / "c.json")

    def test_rejects_modified_or_missing_meal_photo(self):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            pre_dir = build_sample_store(base / "pre", photo_bytes=b"img-original")
            changed_dir = build_sample_store(base / "changed", photo_bytes=b"img-tampered")
            missing_dir = build_sample_store(base / "missing", photo_bytes=None)
            audit_mod.audit_store(pre_dir, base / "a-pre")
            audit_mod.audit_store(changed_dir, base / "a-changed")
            audit_mod.audit_store(missing_dir, base / "a-missing")

            with self.assertRaisesRegex(RuntimeError, "Meal photo changed"):
                audit_mod.compare_audits(base / "a-pre", base / "a-changed", base / "c1.txt", base / "c1.json")
            with self.assertRaisesRegex(RuntimeError, "Meal photo missing"):
                audit_mod.compare_audits(base / "a-pre", base / "a-missing", base / "c2.txt", base / "c2.json")

    def test_rejects_missing_input_with_nonzero_cli_exit(self):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            proc = subprocess.run(
                ["python3", str(AUDIT_SCRIPT), "compare", str(base / "nope1"), str(base / "nope2"), str(base / "c.txt"), str(base / "c.json")],
                capture_output=True,
                text=True,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn("缺少必需的审计结果文件", proc.stderr)

    def test_stage_validation_script_syntax_and_dry_run_include_d05_split(self):
        syntax = subprocess.run(["bash", "-n", str(STAGE_SCRIPT)], capture_output=True, text=True)
        self.assertEqual(syntax.returncode, 0, syntax.stderr)

        dry = subprocess.run([str(STAGE_SCRIPT), "dry-run"], capture_output=True, text=True)
        self.assertEqual(dry.returncode, 0, dry.stderr)
        self.assertIn("D05A", dry.stdout)
        self.assertIn("D05B", dry.stdout)
        self.assertIn("D05C", dry.stdout)
        self.assertIn("25", dry.stdout)

    def _run_launch_triage(self, passcode_required: str):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            fake_bin = base / "bin"
            fake_bin.mkdir()
            xcrun = fake_bin / "xcrun"
            xcrun.write_text(
                f"""#!/usr/bin/env bash
set -euo pipefail
if [[ "$*" == *"process launch"* ]]; then
  echo "ERROR: Unable to launch because Locked" >&2
  exit 1
fi
if [[ "$*" == *"info lockState"* ]]; then
  out=""
  while [[ $# -gt 0 ]]; do
    if [[ "$1" == "--json-output" ]]; then out="$2"; shift 2; else shift; fi
  done
  printf '{{"result":{{"passcodeRequired":{passcode_required}}}}}\\n' > "$out"
  exit 0
fi
exit 2
""",
                encoding="utf-8",
            )
            xcrun.chmod(0o755)
            harness = base / "run_triage.sh"
            harness.write_text(
                f"""#!/usr/bin/env bash
set -u
export PATH="{fake_bin}:$PATH"
artifact_dir="{base}/art"
mkdir -p "$artifact_dir"
result_rows="$artifact_dir/results.tsv"
: > "$result_rows"
device_id="TEST-DEVICE"
bundle_id="com.edward.FitnessApp"
record_result() {{ printf '%s\\t%s\\t%s\\t%s\\n' "$1" "$2" "$3" "$4" >> "$result_rows"; }}
eval "$(awk '/^launch_device_app_with_lock_triage\\(\\)/,/^\\}}/' "{STAGE_SCRIPT}")"
launch_device_app_with_lock_triage D05C "真机启动与锁屏分诊" "$artifact_dir/launch.json" "$artifact_dir/lock.json"
""",
                encoding="utf-8",
            )
            harness.chmod(0o755)
            proc = subprocess.run(["bash", str(harness)], capture_output=True, text=True)
            rows = (base / "art" / "results.tsv").read_text(encoding="utf-8").strip()
            return proc.returncode, rows

    def test_d05c_lock_triage_marks_locked_device_as_blocked_env(self):
        rc, rows = self._run_launch_triage("true")
        self.assertEqual(rc, 0)
        self.assertIn("D05C\tBLOCKED_ENV\t", rows)
        self.assertIn("Locked: passcodeRequired=true", rows)

    def test_d05c_lock_triage_marks_unlocked_launch_failure_as_fail(self):
        rc, rows = self._run_launch_triage("false")
        self.assertEqual(rc, 1)
        self.assertIn("D05C\tFAIL\t", rows)
        self.assertIn("exit=1", rows)


if __name__ == "__main__":
    unittest.main()
