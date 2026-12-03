import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
COMPILE_SCRIPT = ROOT / "scripts/xfit-compile-plan-packets.py"
spec = importlib.util.spec_from_file_location("compile_packets", COMPILE_SCRIPT)
compiler = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compiler)

val_tests_spec = importlib.util.spec_from_file_location(
    "val_tests_for_compile", ROOT / "scripts/tests/test_coach_plan_validation.py"
)
val_tests = importlib.util.module_from_spec(val_tests_spec)
val_tests_spec.loader.exec_module(val_tests)


class CompilePlanPacketsTests(unittest.TestCase):
    def setUp(self):
        self.catalog = json.loads((ROOT / "FitnessApp/Resources/ExerciseArtworkCatalog.json").read_text(encoding="utf-8"))
        self.valid_ids = [
            e["exerciseID"]
            for e in self.catalog["entries"]
            if e.get("artworkID") in self.catalog["artworks"]
        ][:8]
        self.prefs = compiler._load_session_preferences(ROOT / "docs/training/用户训练偏好.md")
        helper = val_tests.CoachPlanValidationTests()
        helper.preferences = self.prefs
        self.plan = helper.make_valid_upper_composite_plan()
        session = self.plan["sessions"][0]
        session["localDay"] = "2026-12-18"
        session["title"] = "上肢综合 · 32组"
        session["guidance"] = "构成：胸2＋背2＋肩2＋腹2。一般热身5分钟，90分钟硬上限。"
        for ex, real_id in zip(session["exercises"], self.valid_ids):
            ex["catalogExerciseID"] = real_id
            ex["equipment"] = "史密斯机"
            ex["volumeUnit"] = "kilogram"
            ex["planPattern"] = "pyramidUp"

    def test_deterministic_compilation_matches_swift_contract_and_is_idempotent(self):
        source_md = "# 2026-12-18 确认方案\n\n完整处方正文。\n"
        compiled_a, manifest_a, _ = compiler.compile_packets(
            copy.deepcopy(self.plan),
            preferences=self.prefs,
            catalog_data=self.catalog,
            source_markdown=source_md,
            confirmation_reference="本人确认12/18方案；REQ-TEST-01",
            confirmed_at="2026-12-13T12:00:00Z",
            preference_revision_code="TP-20261126-11",
        )
        compiled_b, manifest_b, _ = compiler.compile_packets(
            copy.deepcopy(self.plan),
            preferences=self.prefs,
            catalog_data=self.catalog,
            source_markdown=source_md,
            confirmation_reference="本人确认12/18方案；REQ-TEST-01",
            confirmed_at="2026-12-13T12:00:00Z",
            preference_revision_code="TP-20261126-11",
        )
        self.assertEqual(compiled_a[0]["serialized"], compiled_b[0]["serialized"])
        self.assertEqual(manifest_a, manifest_b)

        pkt = compiled_a[0]["packet"]
        self.assertEqual(pkt["version"], 1)
        self.assertEqual(pkt["localDay"], "2026-12-18")
        self.assertEqual(pkt["sourceSHA256"], hashlib.sha256(source_md.encode("utf-8")).hexdigest())
        self.assertEqual(len(pkt["exercises"]), 8)
        self.assertEqual(pkt["exercises"][0]["plannedSets"][0]["actualDefaultPolicyRaw"], "blank")
        self.assertEqual(pkt["exercises"][1]["planPattern"], "pyramidUp")
        self.assertFalse(manifest_a["phoneWriteAuthorized"])

    def test_compiler_refuses_invalid_sequence_or_unregistered_uuid_and_cli_protects_overwrite(self):
        # Swap shoulder press before bench press -> gate must reject compilation
        bad = copy.deepcopy(self.plan)
        ex = bad["sessions"][0]["exercises"]
        bad["sessions"][0]["exercises"] = [ex[0], ex[5], ex[1], ex[2], ex[3], ex[4], ex[6], ex[7]]
        with self.assertRaises(ValueError) as ctx:
            compiler.compile_packets(
                bad,
                preferences=self.prefs,
                catalog_data=self.catalog,
                source_markdown="# bad\n",
                confirmation_reference="REF",
                confirmed_at="2026-12-13T12:00:00Z",
                preference_revision_code="TP-20261126-11",
            )
        self.assertIn("编译前门禁未通过", str(ctx.exception))

        # CLI write + overwrite refusal + --overwrite success
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            rev = tmp_path / "review.json"
            md = tmp_path / "plan.md"
            out_dir = tmp_path / "packets"
            rev.write_text(json.dumps(self.plan, ensure_ascii=False), encoding="utf-8")
            md.write_text("# confirmed\n", encoding="utf-8")

            cmd = [
                sys.executable, str(COMPILE_SCRIPT), str(rev),
                "--source-markdown", str(md),
                "--confirmation-reference", "本人确认；REQ-TEST-02",
                "--confirmed-at", "2026-12-13T12:00:00Z",
                "--preference-revision-code", "TP-20261126-11",
                "--output-dir", str(out_dir),
            ]
            p1 = subprocess.run(cmd, capture_output=True, text=True, check=False)
            self.assertEqual(p1.returncode, 0, p1.stderr)
            self.assertTrue((out_dir / "2026-12-18-packet.json").exists())
            self.assertTrue((out_dir / "packet-manifest.json").exists())

            p2 = subprocess.run(cmd, capture_output=True, text=True, check=False)
            self.assertNotEqual(p2.returncode, 0)
            self.assertIn("目标文件已存在", p2.stderr)

            p3 = subprocess.run(cmd + ["--overwrite"], capture_output=True, text=True, check=False)
            self.assertEqual(p3.returncode, 0, p3.stderr)


if __name__ == "__main__":
    unittest.main()
