import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
REVIEW_SCRIPT = ROOT / "scripts/xfit-review-plan-vs-actual.py"
spec = importlib.util.spec_from_file_location("review_diff", REVIEW_SCRIPT)
review_mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(review_mod)


class ReviewPlanVsActualTests(unittest.TestCase):
    def make_dataset(self):
        ex_bench = "8C2B39A3-8F47-413E-BC5F-93EC3CB313DA"
        ex_row = "C79CFAC1-F36F-48B4-9414-CFD5DDBA36F5"
        ex_press = "7BA6E768-A39E-4320-9940-D3F0C9D16A42"
        return {
            "sourceKind": "backup_json",
            "sourcePath": "/tmp/mock.json",
            "sessions": [
                # Previous week session (for double-upper progression on bench & regression baseline on row/press)
                {"id": "S-PREV", "templateName": "上周综合", "status": "completed", "trainingLocalDay": "2026-11-20", "startedAtTs": 100.0},
                # Early-started Friday session on Thursday 12-03 + same-day cardio (must match Friday packet by UUID overlap!)
                {"id": "S-CARDIO", "templateName": "室内单车骑行", "status": "completed", "trainingLocalDay": "2026-12-03", "startedAtTs": 200.0},
                {"id": "S-EARLY", "templateName": "上肢综合 · 32组", "status": "completed", "trainingLocalDay": "2026-12-03", "startedAtTs": 300.0},
            ],
            "sessionExercises": [
                {"id": "SE-P1", "sessionID": "S-PREV", "exerciseID": ex_bench, "order": 1, "exerciseName": "史密斯平卧推", "equipment": "史密斯机", "volumeUnit": "kilogram", "performanceNotes": ""},
                {"id": "SE-P2", "sessionID": "S-PREV", "exerciseID": ex_row, "order": 2, "exerciseName": "双滑轮低位划船", "equipment": "双滑轮", "volumeUnit": "kilogram", "performanceNotes": ""},
                {"id": "SE-P3", "sessionID": "S-PREV", "exerciseID": ex_press, "order": 3, "exerciseName": "坐姿哑铃肩推", "equipment": "哑铃", "volumeUnit": "kilogram", "performanceNotes": ""},
                {"id": "SE-C1", "sessionID": "S-CARDIO", "exerciseID": "A91B4C2E-7D6F-4E81-9A30-5C1E2B4F8D11", "order": 1, "exerciseName": "室内单车骑行", "equipment": "单车", "volumeUnit": "second", "performanceNotes": ""},
                {"id": "SE-E1", "sessionID": "S-EARLY", "exerciseID": ex_bench, "order": 1, "exerciseName": "史密斯平卧推", "equipment": "史密斯机", "volumeUnit": "kilogram", "performanceNotes": "下次起始量可以加2.5kg"},
                {"id": "SE-E2", "sessionID": "S-EARLY", "exerciseID": ex_row, "order": 2, "exerciseName": "双滑轮低位划船", "equipment": "双滑轮", "volumeUnit": "kilogram", "performanceNotes": ""},
                {"id": "SE-E3", "sessionID": "S-EARLY", "exerciseID": ex_press, "order": 3, "exerciseName": "坐姿哑铃肩推", "equipment": "哑铃", "volumeUnit": "kilogram", "performanceNotes": ""},
            ],
            "setLogs": [
                # Previous: bench 25x14, 30x12 (hit upper); row 35x14, 40x12; press 14x14, 16x12
                {"id": "L1", "sessionID": "S-PREV", "sessionExerciseID": "SE-P1", "exerciseID": ex_bench, "setNumber": 1, "actualWeight": 25.0, "actualReps": 14, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "single", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L2", "sessionID": "S-PREV", "sessionExerciseID": "SE-P1", "exerciseID": ex_bench, "setNumber": 2, "actualWeight": 30.0, "actualReps": 12, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "single", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L3", "sessionID": "S-PREV", "sessionExerciseID": "SE-P2", "exerciseID": ex_row, "setNumber": 1, "actualWeight": 35.0, "actualReps": 14, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "unknown", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L4", "sessionID": "S-PREV", "sessionExerciseID": "SE-P2", "exerciseID": ex_row, "setNumber": 2, "actualWeight": 40.0, "actualReps": 12, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "unknown", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L5", "sessionID": "S-PREV", "sessionExerciseID": "SE-P3", "exerciseID": ex_press, "setNumber": 1, "actualWeight": 14.0, "actualReps": 14, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "single", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L6", "sessionID": "S-PREV", "sessionExerciseID": "SE-P3", "exerciseID": ex_press, "setNumber": 2, "actualWeight": 16.0, "actualReps": 12, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "single", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                # Current early session: bench hit upper again -> PROGRESSION_CANDIDATE + OWNER_NOTE_PRIORITY; row & press dropped reps at same weight -> 2x REGRESSION_WARNING -> Deload triggered!
                {"id": "L7", "sessionID": "S-EARLY", "sessionExerciseID": "SE-E1", "exerciseID": ex_bench, "setNumber": 1, "actualWeight": 25.0, "actualReps": 14, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "single", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L8", "sessionID": "S-EARLY", "sessionExerciseID": "SE-E1", "exerciseID": ex_bench, "setNumber": 2, "actualWeight": 30.0, "actualReps": 12, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "single", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L9", "sessionID": "S-EARLY", "sessionExerciseID": "SE-E2", "exerciseID": ex_row, "setNumber": 1, "actualWeight": 35.0, "actualReps": 12, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "unknown", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L10", "sessionID": "S-EARLY", "sessionExerciseID": "SE-E2", "exerciseID": ex_row, "setNumber": 2, "actualWeight": 40.0, "actualReps": 10, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "unknown", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L11", "sessionID": "S-EARLY", "sessionExerciseID": "SE-E3", "exerciseID": ex_press, "setNumber": 1, "actualWeight": 14.0, "actualReps": 12, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "single", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L12", "sessionID": "S-EARLY", "sessionExerciseID": "SE-E3", "exerciseID": ex_press, "setNumber": 2, "actualWeight": 16.0, "actualReps": 10, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "single", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
            ],
        }

    def test_early_day_matching_progression_regression_and_deload_proposal_signals(self):
        ds = self.make_dataset()
        planned_days = [
            {
                "localDay": "2026-12-04",
                "title": "上肢综合 · 32组",
                "confirmedAt": "2026-11-30T00:00:00Z",
                "exercises": [
                    {
                        "catalogExerciseID": "8C2B39A3-8F47-413E-BC5F-93EC3CB313DA",
                        "displayName": "史密斯平卧推",
                        "volumeUnit": "kilogram",
                        "plannedSets": [
                            {"weight": 25.0, "reps": 14, "prescription": {"repsLower": 12, "repsUpper": 14}},
                            {"weight": 30.0, "reps": 12, "prescription": {"repsLower": 10, "repsUpper": 12}},
                        ],
                    },
                    {
                        "catalogExerciseID": "C79CFAC1-F36F-48B4-9414-CFD5DDBA36F5",
                        "displayName": "双滑轮低位划船",
                        "volumeUnit": "kilogram",
                        "plannedSets": [
                            {"weight": 35.0, "reps": 14, "prescription": {"repsLower": 14, "repsUpper": 14}},
                            {"weight": 40.0, "reps": 12, "prescription": {"repsLower": 12, "repsUpper": 12}},
                        ],
                    },
                    {
                        "catalogExerciseID": "7BA6E768-A39E-4320-9940-D3F0C9D16A42",
                        "displayName": "坐姿哑铃肩推",
                        "volumeUnit": "kilogram",
                        "plannedSets": [
                            {"weight": 14.0, "reps": 14, "prescription": {"repsLower": 12, "repsUpper": 14}},
                            {"weight": 16.0, "reps": 12, "prescription": {"repsLower": 10, "repsUpper": 12}},
                        ],
                    },
                ],
            }
        ]
        report = review_mod.review_plan_vs_actual(ds, planned_days, day_tolerance=1)
        self.assertEqual(report["sessionCount"], 1)
        sr = report["sessions"][0]
        self.assertEqual(sr["matchStatus"], "SHIFTED_DAY")
        self.assertEqual(sr["actualDay"], "2026-12-03")
        self.assertEqual(sr["actualSessionID"], "S-EARLY")

        by_name = {r["displayName"]: r for r in sr["exercises"]}
        self.assertEqual(by_name["史密斯平卧推"]["verdict"], "HIT_UPPER_BOUND")
        self.assertIn("OWNER_NOTE_PRIORITY", by_name["史密斯平卧推"]["signals"])
        self.assertIn("PROGRESSION_CANDIDATE", by_name["史密斯平卧推"]["signals"])
        self.assertEqual(by_name["双滑轮低位划船"]["verdict"], "BELOW_TARGET")
        self.assertIn("REGRESSION_WARNING", by_name["双滑轮低位划船"]["signals"])
        self.assertEqual(by_name["坐姿哑铃肩推"]["verdict"], "ON_TARGET")
        self.assertIn("REGRESSION_WARNING", by_name["坐姿哑铃肩推"]["signals"])

        self.assertTrue(report["deloadSignal"]["triggered"])
        self.assertTrue(report["deloadSignal"]["proposalOnly"])
        self.assertEqual(report["deloadSignal"]["regressedExerciseCount"], 2)

        md = review_mod.render_markdown(report)
        self.assertIn("SHIFTED_DAY", md)
        self.assertIn("PROGRESSION_CANDIDATE", md)
        self.assertIn("触发（仅提案）", md)

    def test_cli_loads_real_packet_folder_against_backup_json(self):
        ex_bench = "8C2B39A3-8F47-413E-BC5F-93EC3CB313DA"
        backup = {
            "exportedAt": 817948800.0,
            "exercises": [{"id": ex_bench, "equipment": "史密斯机"}],
            "sessions": [{"id": "11111111-1111-4111-8111-111111111111", "templateName": "胸日", "statusRaw": "completed", "trainingLocalDay": "2026-12-14", "startedAt": 818985600.0}],
            "sessionExercises": [{"id": "22222222-2222-4222-8222-222222222222", "sessionID": "11111111-1111-4111-8111-111111111111", "exerciseID": ex_bench, "order": 1, "exerciseName": "史密斯平卧推", "volumeUnitRaw": "kilogram", "performanceNotes": ""}],
            "setLogs": [{"id": "33333333-3333-4333-8333-333333333333", "sessionID": "11111111-1111-4111-8111-111111111111", "sessionExerciseID": "22222222-2222-4222-8222-222222222222", "exerciseID": ex_bench, "setNumber": 1, "actualWeight": 25.0, "actualReps": 14, "isCompleted": True, "isWarmup": False}],
        }
        packet = {
            "version": 1,
            "localDay": "2026-12-14",
            "title": "胸部专项",
            "confirmedAt": "2026-12-13T12:00:00Z",
            "exercises": [{"catalogExerciseID": ex_bench, "displayName": "史密斯平卧推", "volumeUnit": "kilogram", "plannedSets": [{"weight": 25.0, "reps": 14, "prescription": {"repsLower": 14, "repsUpper": 14}}]}],
        }
        with tempfile.TemporaryDirectory() as tmp:
            t = Path(tmp)
            bpath = t / "backup.json"
            ppath = t / "2026-12-14-packet.json"
            bpath.write_text(json.dumps(backup, ensure_ascii=False), encoding="utf-8")
            ppath.write_text(json.dumps(packet, ensure_ascii=False), encoding="utf-8")
            proc = subprocess.run(
                [sys.executable, str(REVIEW_SCRIPT), "--backup", str(bpath), "--packets", str(ppath)],
                capture_output=True, text=True, check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("HIT_UPPER_BOUND", proc.stdout)

    def test_zero_overlap_cardio_cannot_steal_strength_session_and_timed_cardio_never_triggers_deload(self):
        ex_row = "C79CFAC1-F36F-48B4-9414-CFD5DDBA36F5"
        ex_cardio = "B14AEC6E-5425-444A-A00E-82DFE44C54EA"
        ds = {
            "sourceKind": "sqlite_store",
            "sourcePath": "/tmp/mock.store",
            "sessions": [
                {"id": "S-OLD-C", "templateName": "旅行单车", "status": "completed", "trainingLocalDay": "2026-11-20", "startedAtTs": 100.0},
                {"id": "S-BACK-EARLY", "templateName": "背部专项", "status": "completed", "trainingLocalDay": "2026-12-01", "startedAtTs": 200.0},
                {"id": "S-CARDIO-1203", "templateName": "室内单车骑行", "status": "completed", "trainingLocalDay": "2026-12-03", "startedAtTs": 300.0},
            ],
            "sessionExercises": [
                {"id": "SE-OC", "sessionID": "S-OLD-C", "exerciseID": ex_cardio, "order": 1, "exerciseName": "单车", "equipment": "单车", "volumeUnit": "second", "performanceNotes": ""},
                {"id": "SE-BE", "sessionID": "S-BACK-EARLY", "exerciseID": ex_row, "order": 1, "exerciseName": "双滑轮低位划船", "equipment": "双滑轮", "volumeUnit": "kilogram", "performanceNotes": ""},
                {"id": "SE-C3", "sessionID": "S-CARDIO-1203", "exerciseID": ex_cardio, "order": 1, "exerciseName": "单车", "equipment": "单车", "volumeUnit": "second", "performanceNotes": ""},
            ],
            "setLogs": [
                {"id": "L-OC", "sessionID": "S-OLD-C", "sessionExerciseID": "SE-OC", "exerciseID": ex_cardio, "setNumber": 1, "actualWeight": 0.0, "actualReps": 2400, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "bilateral", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L-BE", "sessionID": "S-BACK-EARLY", "sessionExerciseID": "SE-BE", "exerciseID": ex_row, "setNumber": 1, "actualWeight": 35.0, "actualReps": 14, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "unknown", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
                {"id": "L-C3", "sessionID": "S-CARDIO-1203", "sessionExerciseID": "SE-C3", "exerciseID": ex_cardio, "setNumber": 1, "actualWeight": 0.0, "actualReps": 1800, "isCompleted": True, "isWarmup": False, "isReduced": False, "weightSide": "bilateral", "repsSide": "bilateral", "bandResistance": None, "rir": None, "isPRTest": False},
            ],
        }
        planned = [
            {"localDay": "2026-12-01", "title": "单车有氧", "confirmedAt": "2026-11-30T00:00:00Z", "exercises": [{"catalogExerciseID": "A91B4C2E-7D6F-4E81-9A30-5C1E2B4F8D11", "displayName": "单车", "volumeUnit": "second", "plannedSets": [{"weight": 0.0, "reps": 1800, "prescription": {"repsLower": 1800, "repsUpper": 1800}}]}]},
            {"localDay": "2026-12-02", "title": "背部专项", "confirmedAt": "2026-11-30T00:00:00Z", "exercises": [{"catalogExerciseID": ex_row, "displayName": "双滑轮低位划船", "volumeUnit": "kilogram", "plannedSets": [{"weight": 35.0, "reps": 14, "prescription": {"repsLower": 14, "repsUpper": 14}}]}]},
            {"localDay": "2026-12-03", "title": "单车30分", "confirmedAt": "2026-11-30T00:00:00Z", "exercises": [{"catalogExerciseID": ex_cardio, "displayName": "单车", "volumeUnit": "second", "plannedSets": [{"weight": 0.0, "reps": 1800, "prescription": {"repsLower": 1800, "repsUpper": 1800}}]}]},
        ]
        rep = review_mod.review_plan_vs_actual(ds, planned, day_tolerance=1)
        by_day = {s["plannedDay"]: s for s in rep["sessions"]}
        self.assertEqual(by_day["2026-12-01"]["matchStatus"], "UNMATCHED")
        self.assertEqual(by_day["2026-12-02"]["actualSessionID"], "S-BACK-EARLY")
        self.assertEqual(by_day["2026-12-02"]["matchStatus"], "SHIFTED_DAY")
        self.assertEqual(by_day["2026-12-03"]["exercises"][0]["signals"], [])
        self.assertFalse(rep["deloadSignal"]["triggered"])


if __name__ == "__main__":
    unittest.main()
