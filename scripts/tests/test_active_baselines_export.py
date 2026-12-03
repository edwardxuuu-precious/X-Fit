import importlib.util
import json
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest
import uuid

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts/xfit-export-active-baselines.py"
spec = importlib.util.spec_from_file_location("active_baselines", SCRIPT)
baselines_mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(baselines_mod)


def uuid_bytes(value):
    return uuid.UUID(value).bytes


class ActiveBaselinesExportTests(unittest.TestCase):
    def build_sample_sqlite(self, db_path):
        conn = sqlite3.connect(db_path)
        conn.executescript(
            """
            CREATE TABLE ZEXERCISE (ZID BLOB, ZEQUIPMENT TEXT);
            CREATE TABLE ZWORKOUTSESSION (
                ZID BLOB, ZTEMPLATENAME TEXT, ZSTATUSRAW TEXT,
                ZTRAININGLOCALDAY TEXT, ZTRAININGTIMEZONEIDENTIFIER TEXT,
                ZSTARTEDAT REAL, ZCOMPLETEDAT REAL, ZNOTES TEXT
            );
            CREATE TABLE ZSESSIONEXERCISE (
                ZID BLOB, ZSESSIONID BLOB, ZEXERCISEID BLOB, ZORDER INTEGER,
                ZEXERCISENAME TEXT, ZMUSCLEGROUP TEXT, ZEQUIPMENTSNAPSHOT TEXT,
                ZVOLUMEUNITRAW TEXT, ZFEELINGRAW TEXT, ZPERFORMANCENOTES TEXT
            );
            CREATE TABLE ZSETLOG (
                ZID BLOB, ZSESSIONID BLOB, ZSESSIONEXERCISEID BLOB, ZEXERCISEID BLOB,
                ZSETNUMBER INTEGER, ZACTUALWEIGHT REAL, ZACTUALREPS INTEGER,
                ZISCOMPLETED INTEGER, ZISWARMUP INTEGER, ZACTUALWEIGHTISBLANK INTEGER,
                ZACTUALWEIGHTSIDERAW TEXT, ZACTUALREPSSIDERAW TEXT,
                ZACTUALBANDRESISTANCE TEXT, ZRIR REAL, ZISPRTEST INTEGER,
                ZREDUCTIONORDER INTEGER
            );
            """
        )
        ex_bench = "8C2B39A3-8F47-413E-BC5F-93EC3CB313DA"
        ex_old = "11111111-1111-4111-8111-111111111111"
        s_new = "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA"
        s_inprog = "BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB"
        s_old = "CCCCCCCC-CCCC-4CCC-8CCC-CCCCCCCCCCCC"
        se_new = "D1111111-1111-4111-8111-111111111111"
        se_inprog = "D2222222-2222-4222-8222-222222222222"
        se_old = "D3333333-3333-4333-8333-333333333333"

        conn.execute("INSERT INTO ZEXERCISE VALUES (?, ?)", (uuid_bytes(ex_bench), "史密斯机"))
        conn.execute("INSERT INTO ZEXERCISE VALUES (?, ?)", (uuid_bytes(ex_old), "哑铃"))
        conn.execute(
            "INSERT INTO ZWORKOUTSESSION VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (uuid_bytes(s_new), "胸部专项", "completed", "2026-11-30", "Asia/Shanghai", 817776000.0, 817780000.0, ""),
        )
        conn.execute(
            "INSERT INTO ZWORKOUTSESSION VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (uuid_bytes(s_inprog), "进行中草稿", "inProgress", "2026-12-03", "Asia/Shanghai", 818035200.0, None, ""),
        )
        conn.execute(
            "INSERT INTO ZWORKOUTSESSION VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (uuid_bytes(s_old), "旧课", "completed", "2026-09-01", "Asia/Shanghai", 810000000.0, 810003600.0, ""),
        )
        conn.execute(
            "INSERT INTO ZSESSIONEXERCISE VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                uuid_bytes(se_new), uuid_bytes(s_new), uuid_bytes(ex_bench), 1,
                "Smith Bench Press", "胸部", "史密斯机", "kilogram", "good",
                "来源 Apple Notes 导入说明\n下次起始量可以加2.5kg",
            ),
        )
        conn.execute(
            "INSERT INTO ZSESSIONEXERCISE VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                uuid_bytes(se_inprog), uuid_bytes(s_inprog), uuid_bytes(ex_bench), 1,
                "Smith Bench Press", "胸部", "史密斯机", "kilogram", None, "草稿不该算基线",
            ),
        )
        conn.execute(
            "INSERT INTO ZSESSIONEXERCISE VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                uuid_bytes(se_old), uuid_bytes(s_old), uuid_bytes(ex_old), 1,
                "旧哑铃动作", "肩部", "哑铃", "kilogram", "good", "",
            ),
        )

        # Warmup + 2 completed working sets + 1 uncompleted set on s_new
        logs = [
            ("E1111111-1111-4111-8111-111111111111", s_new, se_new, ex_bench, 0, 15.0, 6, 1, 1, 0, "single", "bilateral", None, None, 0, None),
            ("E2222222-2222-4222-8222-222222222222", s_new, se_new, ex_bench, 1, 25.0, 14, 1, 0, 0, "single", "bilateral", None, None, 0, None),
            ("E3333333-3333-4333-8333-333333333333", s_new, se_new, ex_bench, 2, 30.0, 12, 1, 0, 0, "single", "bilateral", None, None, 0, None),
            ("E4444444-4444-4444-8444-444444444444", s_new, se_new, ex_bench, 3, 40.0, 8, 0, 0, 0, "single", "bilateral", None, None, 0, None),
            # In-progress set must be ignored
            ("E5555555-5555-4555-8555-555555555555", s_inprog, se_inprog, ex_bench, 1, 99.0, 99, 1, 0, 0, "single", "bilateral", None, None, 0, None),
            # Old completed session outside 42-day window -> included as fallback with withinWindow=False
            ("E6666666-6666-4666-8666-666666666666", s_old, se_old, ex_old, 1, 12.0, 12, 1, 0, 0, "single", "bilateral", None, None, 0, None),
        ]
        for row in logs:
            conn.execute(
                "INSERT INTO ZSETLOG VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                (uuid_bytes(row[0]), uuid_bytes(row[1]), uuid_bytes(row[2]), uuid_bytes(row[3]), *row[4:]),
            )
        conn.commit()
        conn.close()
        return ex_bench, ex_old

    def test_sqlite_export_excludes_in_progress_warmups_and_flags_window_fallback(self):
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "default.store"
            ex_bench, ex_old = self.build_sample_sqlite(db_path)
            before_bytes = db_path.read_bytes()

            dataset = baselines_mod.NOTES.load_from_sqlite(db_path)
            report = baselines_mod.extract_baselines(dataset, since_days=42)

            self.assertEqual(db_path.read_bytes(), before_bytes)
            self.assertEqual(report["latestCompletedTrainingDay"], "2026-11-30")
            self.assertEqual(report["summary"], {"totalExercises": 2, "withinWindowCount": 1, "outsideWindowFallbackCount": 1})

            by_id = {item["exerciseID"]: item for item in report["exercises"]}
            bench = by_id[ex_bench]
            self.assertTrue(bench["withinWindow"])
            self.assertEqual(bench["latestTrainingDay"], "2026-11-30")
            self.assertEqual(len(bench["latestWorkingSets"]), 2)
            self.assertEqual(bench["latestSetsCompact"], "25×14 / 30×12")
            self.assertEqual(bench["latestWeightSides"], ["single"])
            self.assertEqual(bench["latestRepsSides"], ["bilateral"])
            self.assertEqual(bench["latestOwnerNote"], "下次起始量可以加2.5kg")

            old_item = by_id[ex_old]
            self.assertFalse(old_item["withinWindow"])
            self.assertEqual(old_item["latestTrainingDay"], "2026-09-01")

            win_only = baselines_mod.extract_baselines(dataset, since_days=42, within_window_only=True)
            self.assertEqual([e["exerciseID"] for e in win_only["exercises"]], [ex_bench])

            by_group = baselines_mod.extract_baselines(dataset, since_days=42, muscle_groups=["肩"])
            self.assertEqual([e["exerciseID"] for e in by_group["exercises"]], [ex_old])

    def test_backup_json_cli_filter_and_markdown_rendering(self):
        ex_row = "C79CFAC1-F36F-48B4-9414-CFD5DDBA36F5"
        ex_other = "7BA6E768-A39E-4320-9940-D3F0C9D16A42"
        backup = {
            "exportedAt": "2026-12-03T12:00:00Z",
            "exercises": [
                {"id": ex_row, "equipment": "双滑轮机"},
                {"id": ex_other, "equipment": "哑铃"},
            ],
            "sessions": [
                {
                    "id": "11111111-1111-4111-8111-111111111111",
                    "templateName": "背部专项",
                    "statusRaw": "completed",
                    "trainingLocalDay": "2026-12-02",
                    "trainingTimeZoneIdentifier": "Asia/Shanghai",
                    "startedAt": 817948800.0,
                }
            ],
            "sessionExercises": [
                {
                    "id": "22222222-2222-4222-8222-222222222222",
                    "sessionID": "11111111-1111-4111-8111-111111111111",
                    "exerciseID": ex_row,
                    "order": 1,
                    "exerciseName": "Dual Pulley Low Row",
                    "muscleGroup": "背部",
                    "equipmentSnapshot": "双滑轮机",
                    "volumeUnitRaw": "kilogram",
                    "performanceNotes": "",
                },
                {
                    "id": "33333333-3333-4333-8333-333333333333",
                    "sessionID": "11111111-1111-4111-8111-111111111111",
                    "exerciseID": ex_other,
                    "order": 2,
                    "exerciseName": "坐姿哑铃肩推",
                    "muscleGroup": "肩部",
                    "equipmentSnapshot": "哑铃",
                    "volumeUnitRaw": "kilogram",
                    "performanceNotes": "",
                },
            ],
            "setLogs": [
                {
                    "id": "44444444-4444-4444-8444-444444444444",
                    "sessionID": "11111111-1111-4111-8111-111111111111",
                    "sessionExerciseID": "22222222-2222-4222-8222-222222222222",
                    "exerciseID": ex_row,
                    "setNumber": 1,
                    "actualWeight": 35.0,
                    "actualReps": 14,
                    "isCompleted": True,
                    "isWarmup": False,
                    "actualWeightSideRaw": None,
                    "actualRepsSideRaw": "bilateral",
                },
                {
                    "id": "55555555-5555-4555-8555-555555555555",
                    "sessionID": "11111111-1111-4111-8111-111111111111",
                    "sessionExerciseID": "33333333-3333-4333-8333-333333333333",
                    "exerciseID": ex_other,
                    "setNumber": 1,
                    "actualWeight": 14.0,
                    "actualReps": 14,
                    "isCompleted": True,
                    "isWarmup": False,
                    "actualWeightSideRaw": "single",
                    "actualRepsSideRaw": "bilateral",
                },
            ],
        }
        with tempfile.TemporaryDirectory() as tmp:
            backup_path = Path(tmp) / "backup.json"
            json_out = Path(tmp) / "baselines.json"
            backup_path.write_text(json.dumps(backup, ensure_ascii=False), encoding="utf-8")

            proc = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--backup",
                    str(backup_path),
                    "--exercise-ids",
                    ex_row,
                    "--format",
                    "markdown",
                    "--json-output",
                    str(json_out),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("Dual Pulley Low Row", proc.stdout)
            self.assertIn("35×14", proc.stdout)
            self.assertNotIn("坐姿哑铃肩推", proc.stdout)
            saved = json.loads(json_out.read_text(encoding="utf-8"))
            self.assertEqual(saved["summary"]["totalExercises"], 1)
            self.assertEqual(saved["exercises"][0]["latestWeightSides"], ["unknown"])


if __name__ == "__main__":
    unittest.main()
