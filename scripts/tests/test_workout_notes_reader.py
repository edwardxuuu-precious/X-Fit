"""Behavior tests for read-only workout notes extraction (SQLite stores and JSON backups)."""
import datetime as dt
import importlib.util
import json
from pathlib import Path
import sqlite3
import struct
import subprocess
import sys
import tempfile
import unittest
import uuid

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts/xfit-read-workout-notes.py"
spec = importlib.util.spec_from_file_location("workout_notes_reader", SCRIPT)
reader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reader)


def apple_seconds(iso_text):
    return dt.datetime.fromisoformat(iso_text).timestamp() - reader.APPLE_EPOCH_OFFSET


def backup_date_bits(iso_text):
    seconds = apple_seconds(iso_text)
    return str(struct.unpack("!Q", struct.pack("!d", seconds))[0])


def create_test_store(path):
    conn = sqlite3.connect(path)
    conn.executescript(
        """
        CREATE TABLE ZEXERCISE (ZID BLOB, ZEQUIPMENT TEXT);
        CREATE TABLE ZWORKOUTSESSION (
            ZID BLOB, ZTEMPLATENAME TEXT, ZSTATUSRAW TEXT, ZTRAININGLOCALDAY TEXT,
            ZTRAININGTIMEZONEIDENTIFIER TEXT, ZSTARTEDAT REAL, ZCOMPLETEDAT REAL, ZNOTES TEXT
        );
        CREATE TABLE ZSESSIONEXERCISE (
            ZID BLOB, ZSESSIONID BLOB, ZEXERCISEID BLOB, ZORDER INTEGER, ZEXERCISENAME TEXT,
            ZMUSCLEGROUP TEXT, ZEQUIPMENTSNAPSHOT TEXT, ZVOLUMEUNITRAW TEXT,
            ZFEELINGRAW TEXT, ZPERFORMANCENOTES TEXT
        );
        CREATE TABLE ZSETLOG (
            ZID BLOB, ZSESSIONID BLOB, ZSESSIONEXERCISEID BLOB, ZEXERCISEID BLOB,
            ZSETNUMBER INTEGER, ZACTUALWEIGHT REAL, ZACTUALREPS INTEGER,
            ZISCOMPLETED INTEGER, ZISWARMUP INTEGER, ZACTUALWEIGHTISBLANK INTEGER,
            ZACTUALWEIGHTSIDERAW TEXT, ZACTUALREPSSIDERAW TEXT, ZACTUALBANDRESISTANCE TEXT,
            ZRIR INTEGER, ZISPRTEST INTEGER, ZREDUCTIONORDER INTEGER
        );
        """
    )
    return conn


class WorkoutNotesReaderTests(unittest.TestCase):
    def test_sqlite_extraction_filters_system_notes_and_tracks_pending_vs_superseded(self):
        ex_bench = uuid.UUID("8C2B39A3-8F47-413E-BC5F-93EC3CB313DA")
        ex_band = uuid.UUID("A526BB3F-8C75-4EED-B39F-75B2391D66FD")
        ex_squat = uuid.UUID("11111111-1111-4111-8111-111111111111")
        ex_sys = uuid.UUID("22222222-2222-4222-8222-222222222222")

        s_old = uuid.UUID("10000000-0000-4000-8000-000000000001")
        s_new = uuid.UUID("10000000-0000-4000-8000-000000000002")
        s_draft = uuid.UUID("10000000-0000-4000-8000-000000000003")

        se_band_old = uuid.UUID("20000000-0000-4000-8000-000000000001")
        se_band_new = uuid.UUID("20000000-0000-4000-8000-000000000002")
        se_bench_new = uuid.UUID("20000000-0000-4000-8000-000000000003")
        se_squat_mixed = uuid.UUID("20000000-0000-4000-8000-000000000004")
        se_sys_only = uuid.UUID("20000000-0000-4000-8000-000000000005")
        se_draft_note = uuid.UUID("20000000-0000-4000-8000-000000000006")

        with tempfile.TemporaryDirectory() as folder:
            store = Path(folder) / "default.store"
            conn = create_test_store(store)
            conn.executemany(
                "INSERT INTO ZEXERCISE VALUES (?, ?)",
                [
                    (ex_bench.bytes, "史密斯机"),
                    (ex_band.bytes, "弹力带"),
                    (ex_squat.bytes, "杠铃"),
                    (ex_sys.bytes, "龙门架"),
                ],
            )
            conn.executemany(
                "INSERT INTO ZWORKOUTSESSION VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                [
                    (
                        s_old.bytes,
                        "下肢前链",
                        "completed",
                        "2026-11-23",
                        "Asia/Shanghai",
                        apple_seconds("2026-11-23T08:46:00+08:00"),
                        apple_seconds("2026-11-23T09:46:00+08:00"),
                        "来源 Apple Notes「Nov 23」。",
                    ),
                    (
                        s_new.bytes,
                        "胸部专项＋三头＋核心 · 32组",
                        "completed",
                        "2026-11-30",
                        "Asia/Shanghai",
                        apple_seconds("2026-11-30T08:54:00+08:00"),
                        apple_seconds("2026-11-30T10:15:00+08:00"),
                        "今天整体睡眠略差，下次主项先看热身状态",
                    ),
                    (
                        s_draft.bytes,
                        "背部草稿",
                        "in_progress",
                        "2026-12-01",
                        "Asia/Shanghai",
                        apple_seconds("2026-12-01T09:00:00+08:00"),
                        None,
                        "",
                    ),
                ],
            )
            conn.executemany(
                "INSERT INTO ZSESSIONEXERCISE VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                [
                    (se_band_old.bytes, s_old.bytes, ex_band.bytes, 0, "弹力带抗旋转推", "核心", "弹力带", "count", "good", "黑色 应该是10kg\n"),
                    (se_band_new.bytes, s_new.bytes, ex_band.bytes, 0, "弹力带抗旋转推", "核心", "弹力带", "count", "good", ""),
                    (se_bench_new.bytes, s_new.bytes, ex_bench.bytes, 1, "Smith Bench Press", "胸部", "史密斯机", "kilogram", "good", "下次起始量可以加2.5kg"),
                    (
                        se_squat_mixed.bytes,
                        s_old.bytes,
                        ex_squat.bytes,
                        1,
                        "深蹲",
                        "腿部",
                        "",
                        "kilogram",
                        "hard",
                        "深蹲15次太累腰，12次为上限。\n本人确认动作更正为「深蹲」。",
                    ),
                    (
                        se_sys_only.bytes,
                        s_new.bytes,
                        ex_sys.bytes,
                        2,
                        "Cable Fly",
                        "胸部",
                        "龙门架",
                        "kilogram",
                        "good",
                        "本人确认动作更正为「Cable Fly」，原计划动作「绳索反向飞鸟」。",
                    ),
                    (se_draft_note.bytes, s_draft.bytes, ex_bench.bytes, 0, "Smith Bench Press", "胸部", "史密斯机", "kilogram", None, "进行中临时备注"),
                ],
            )
            conn.executemany(
                "INSERT INTO ZSETLOG VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                [
                    # Old band completed working set
                    (uuid.uuid4().bytes, s_old.bytes, se_band_old.bytes, ex_band.bytes, 1, 0.0, 10, 1, 0, 0, "bilateral", "bilateral", None, None, 0, None),
                    # New band completed working set (supersedes old band note)
                    (uuid.uuid4().bytes, s_new.bytes, se_band_new.bytes, ex_band.bytes, 1, 0.0, 10, 1, 0, 0, "bilateral", "bilateral", "10", None, 0, None),
                    # Bench warmup (excluded from working sets), 2 completed working sets, 1 incomplete, 1 reduced
                    (uuid.uuid4().bytes, s_new.bytes, se_bench_new.bytes, ex_bench.bytes, 0, 15.0, 6, 1, 1, 0, "single", "bilateral", None, None, 0, None),
                    (uuid.uuid4().bytes, s_new.bytes, se_bench_new.bytes, ex_bench.bytes, 1, 25.0, 14, 1, 0, 0, "single", "bilateral", None, None, 0, None),
                    (uuid.uuid4().bytes, s_new.bytes, se_bench_new.bytes, ex_bench.bytes, 2, 40.0, 8, 1, 0, 0, "single", "bilateral", None, 2, 1, None),
                    (uuid.uuid4().bytes, s_new.bytes, se_bench_new.bytes, ex_bench.bytes, 3, 45.0, 6, 0, 0, 0, "single", "bilateral", None, None, 0, None),
                    (uuid.uuid4().bytes, s_new.bytes, se_bench_new.bytes, ex_bench.bytes, 4, 30.0, 10, 1, 0, 0, "single", "bilateral", None, None, 0, 1),
                    # Squat completed working set
                    (uuid.uuid4().bytes, s_old.bytes, se_squat_mixed.bytes, ex_squat.bytes, 1, 40.0, 12, 1, 0, 0, "single", "bilateral", None, None, 0, None),
                ],
            )
            conn.commit()
            conn.close()

            dataset = reader.load_from_sqlite(store)
            report = reader.extract_notes(dataset)

            self.assertEqual(report["summary"]["pendingOwnerNotes"], 3)
            self.assertEqual(report["summary"]["historicalOwnerNotes"], 1)
            self.assertEqual(report["summary"]["inProgressOwnerNotes"], 1)
            self.assertEqual(report["summary"]["systemImportNotesFiltered"], 2)

            pending_by_key = {item["noteKey"]: item for item in report["pendingNotes"]}
            bench_key = f"exercise:{str(se_bench_new).upper()}"
            squat_key = f"exercise:{str(se_squat_mixed).upper()}"
            session_key = f"session:{str(s_new).upper()}"
            self.assertEqual(set(pending_by_key), {bench_key, squat_key, session_key})

            bench = pending_by_key[bench_key]
            self.assertEqual(bench["noteText"], "下次起始量可以加2.5kg")
            self.assertIn("load_adjustment", bench["signalHints"])
            self.assertEqual(bench["warmupSetsCount"], 1)
            self.assertEqual(len(bench["completedWorkingSets"]), 2)
            self.assertEqual(bench["completedWorkingSets"][0]["weight"], 25)
            self.assertEqual(bench["completedWorkingSets"][1]["isPRTest"], True)
            self.assertEqual(bench["completedWorkingSets"][1]["rir"], 2)

            # Mixed owner + system correction stays in owner notes with full original noteText intact
            squat = pending_by_key[squat_key]
            self.assertEqual(squat["equipment"], "杠铃")
            self.assertEqual(squat["ownerText"], "深蹲15次太累腰，12次为上限。")
            self.assertIn("本人确认动作更正为", squat["noteText"])

            # Superseded band note drops out of pending into historical reference
            band_key = f"exercise:{str(se_band_old).upper()}"
            self.assertEqual(report["historicalOwnerNotes"][0]["noteKey"], band_key)
            self.assertEqual(report["historicalOwnerNotes"][0]["newerCompletedSessions"][0]["trainingLocalDay"], "2026-11-30")

            # In-progress draft note stays isolated from completed pending notes
            self.assertEqual(report["inProgressNotes"][0]["noteText"], "进行中临时备注")

            # Consuming applied notes is idempotent and leaves deferred/clarification notes pending
            consumed_file = Path(folder) / "consumed.json"
            consumed_file.write_text(
                json.dumps(
                    {
                        "noteResponses": [
                            {"noteKey": bench_key, "disposition": "applied"},
                            {"noteKey": squat_key, "disposition": "deferred"},
                        ]
                    },
                    ensure_ascii=False,
                ),
                encoding="utf-8",
            )
            consumed_keys = reader.load_consumed_keys(consumed_file)
            second_run = reader.extract_notes(dataset, consumed_keys=consumed_keys)
            second_pending_keys = {item["noteKey"] for item in second_run["pendingNotes"]}
            self.assertNotIn(bench_key, second_pending_keys)
            self.assertIn(squat_key, second_pending_keys)
            self.assertEqual([item["noteKey"] for item in second_run["consumedOwnerNotes"]], [bench_key])

    def test_backup_json_with_bitpattern_dates_and_cli_markdown_output(self):
        ex_id = "E914D0E3-85B1-405B-842B-17C8113C9CA3"
        s_id = "2FE644A9-B15A-45E4-8233-06211EDACF3C"
        se_id = "170411C5-DC4D-444E-A552-77EADE07AC3C"
        backup = {
            "schemaVersion": 17,
            "exportedAt": backup_date_bits("2026-12-01T11:42:00+08:00"),
            "exercises": [{"id": ex_id, "equipment": "史密斯机"}],
            "sessions": [
                {
                    "id": s_id,
                    "templateName": "胸部专项＋三头＋核心 · 32组",
                    "statusRaw": "completed",
                    "trainingLocalDay": None,
                    "trainingTimeZoneIdentifier": "Asia/Shanghai",
                    "startedAt": backup_date_bits("2026-11-30T08:54:17+08:00"),
                    "completedAt": backup_date_bits("2026-11-30T10:05:00+08:00"),
                    "notes": "",
                }
            ],
            "sessionExercises": [
                {
                    "id": se_id,
                    "sessionID": s_id,
                    "exerciseID": ex_id,
                    "order": 2,
                    "exerciseName": "史密斯上斜卧推",
                    "muscleGroup": "胸部",
                    "equipmentSnapshot": "史密斯机",
                    "volumeUnitRaw": "kilogram",
                    "feelingRaw": "good",
                    "performanceNotes": "基准可+2.5",
                }
            ],
            "setLogs": [
                {
                    "id": str(uuid.uuid4()),
                    "sessionID": s_id,
                    "sessionExerciseID": se_id,
                    "exerciseID": ex_id,
                    "setNumber": 1,
                    "actualWeight": 20.0,
                    "actualReps": 12,
                    "isCompleted": True,
                    "isWarmup": False,
                    "actualWeightIsBlank": False,
                    "actualWeightSideRaw": "single",
                    "actualRepsSideRaw": "bilateral",
                },
                {
                    "id": str(uuid.uuid4()),
                    "sessionID": s_id,
                    "sessionExerciseID": se_id,
                    "exerciseID": ex_id,
                    "setNumber": 2,
                    "actualWeight": 22.5,
                    "actualReps": 12,
                    "isCompleted": True,
                    "isWarmup": False,
                    "actualWeightIsBlank": False,
                    "actualWeightSideRaw": "single",
                    "actualRepsSideRaw": "bilateral",
                },
            ],
        }
        with tempfile.TemporaryDirectory() as folder:
            backup_path = Path(folder) / "backup.json"
            out_json = Path(folder) / "notes.json"
            backup_path.write_text(json.dumps(backup, ensure_ascii=False), encoding="utf-8")

            proc = subprocess.run(
                [sys.executable, str(SCRIPT), "--backup", str(backup_path), "--format", "markdown", "--json-output", str(out_json)],
                capture_output=True,
                text=True,
                check=True,
            )
            self.assertIn("2026-11-30", proc.stdout)
            self.assertIn("史密斯上斜卧推", proc.stdout)
            self.assertIn("基准可+2.5", proc.stdout)
            self.assertIn("20×12 / 22.5×12", proc.stdout)

            saved = json.loads(out_json.read_text(encoding="utf-8"))
            self.assertEqual(saved["sourceKind"], "backup_json")
            self.assertEqual(saved["latestCompletedTrainingDay"], "2026-11-30")
            self.assertEqual(saved["pendingNotes"][0]["noteKey"], f"exercise:{se_id}")

    def test_explicit_exercise_filter_keeps_older_notes_unless_since_days_explicit(self):
        ex_old = "33333333-3333-4333-8333-333333333333"
        ex_new = "44444444-4444-4444-8444-444444444444"
        dataset = {
            "sourceKind": "backup_json",
            "sourcePath": "/tmp/fake.json",
            "exportedAt": None,
            "sessions": [
                {"id": "S1", "templateName": "旧腿", "status": "completed", "trainingLocalDay": "2026-07-07", "timeZone": "Asia/Shanghai", "startedAtTs": 1.0, "startedAtLocal": None, "completedAtLocal": None, "notes": ""},
                {"id": "S2", "templateName": "新胸", "status": "completed", "trainingLocalDay": "2026-11-30", "timeZone": "Asia/Shanghai", "startedAtTs": 2.0, "startedAtLocal": None, "completedAtLocal": None, "notes": ""},
            ],
            "sessionExercises": [
                {"id": "SE1", "sessionID": "S1", "exerciseID": ex_old, "order": 0, "exerciseName": "深蹲", "muscleGroup": "腿部", "equipment": "杠铃", "volumeUnit": "kilogram", "feeling": None, "performanceNotes": "下次单边减 10"},
                {"id": "SE2", "sessionID": "S2", "exerciseID": ex_new, "order": 0, "exerciseName": "卧推", "muscleGroup": "胸部", "equipment": "史密斯机", "volumeUnit": "kilogram", "feeling": "good", "performanceNotes": "基准可+2.5"},
            ],
            "setLogs": [],
        }

        default_report = reader.extract_notes(dataset, since_days=90)
        self.assertEqual([n["exerciseID"] for n in default_report["pendingNotes"]], [ex_new])

        targeted_report = reader.extract_notes(dataset, since_days=90, exercise_ids=[ex_old])
        self.assertEqual([n["exerciseID"] for n in targeted_report["pendingNotes"]], [ex_old])

        narrow_report = reader.extract_notes(dataset, since_days=30, exercise_ids=[ex_old], since_days_explicit=True)
        self.assertEqual(narrow_report["pendingNotes"], [])


if __name__ == "__main__":
    unittest.main()
