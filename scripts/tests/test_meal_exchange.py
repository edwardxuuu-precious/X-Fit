import importlib.util
from pathlib import Path
import tempfile
import unittest
import base64
import uuid
import json
import sys
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("meal_exchange", Path(__file__).parents[1] / "xfit-meal-exchange.py")
exchange = importlib.util.module_from_spec(spec)
spec.loader.exec_module(exchange)


class MealExchangeTests(unittest.TestCase):
    def test_confirmed_training_commands_require_exact_payload_and_bind_app_receipt(self):
        operations = {
            "training-preview": "previewTrainingPlan",
            "training-apply": "applyTrainingPlan",
            "training-readback": "readTrainingPlan",
            "daily-training-preview": "previewDailyTrainingPlan",
            "daily-training-apply": "applyDailyTrainingPlan",
            "daily-training-readback": "readDailyTrainingPlan",
            "schedule-adjust": "adjustSchedule",
        }
        for command, operation in operations.items():
            with self.subTest(command=command), tempfile.TemporaryDirectory() as folder:
                root = Path(folder)
                payload = root / "confirmed.json"
                payload.write_text('{"confirmedFixture":true}')
                digest = exchange.hashlib.sha256(payload.read_bytes()).hexdigest()
                output = root / "result"

                def device_boundary(arguments, receipt):
                    if arguments[:2] == ["copy", "from"]:
                        request = json.loads((output / "request.json").read_text())
                        self.assertEqual(request["operation"], operation)
                        self.assertEqual(request["approvedSHA256"], digest)
                        result = output / "result"
                        result.mkdir()
                        (result / "receipt.json").write_text(json.dumps({
                            "requestID": request["id"], "status": "completed", "message": "isolated transport fixture"
                        }))
                    return {}

                arguments = ["xfit-meal-exchange.py", command, "--device", "isolated-device", "--output", str(output),
                             "--payload", str(payload), "--approved-sha256", digest]
                with patch.object(sys, "argv", arguments), patch.object(exchange, "device_command", side_effect=device_boundary):
                    exchange.main()

    def test_schedule_adjust_requires_payload_and_prints_result_digest(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            payload = root / "adjust.json"
            payload_bytes = b'{"version":1,"confirmationReference":"REF-1","reason":"swap","action":{"kind":"reschedule"}}'
            payload.write_bytes(payload_bytes)
            digest = exchange.hashlib.sha256(payload_bytes).hexdigest()
            output = root / "out"
            result_bytes = b'{"applied":true,"kind":"swap"}'
            result_digest = exchange.hashlib.sha256(result_bytes).hexdigest()

            def device_boundary(arguments, receipt):
                if arguments[:2] == ["copy", "from"]:
                    request = json.loads((output / "request.json").read_text())
                    self.assertEqual(request["operation"], "adjustSchedule")
                    self.assertEqual(request["approvedSHA256"], digest)
                    result = output / "result"
                    result.mkdir()
                    (result / "schedule-adjustment-result.json").write_bytes(result_bytes)
                    (result / "receipt.json").write_text(json.dumps({
                        "requestID": request["id"],
                        "status": "completed",
                        "message": "已互换 2 项日程日期，原处方与确认记录保持不变。"
                    }))
                return {}

            arguments = [
                "xfit-meal-exchange.py", "schedule-adjust",
                "--device", "isolated-device", "--output", str(output),
                "--payload", str(payload), "--approved-sha256", digest,
            ]
            from io import StringIO
            stdout = StringIO()
            with patch.object(sys, "argv", arguments), \
                 patch.object(exchange, "device_command", side_effect=device_boundary), \
                 patch.object(sys, "stdout", stdout):
                exchange.main()
            self.assertIn(f"schedule-adjustment-result.json SHA-256: {result_digest}", stdout.getvalue())

            missing_payload_output = root / "missing"
            with patch.object(sys, "argv", ["xfit-meal-exchange.py", "schedule-adjust", "--device", "isolated-device", "--output", str(missing_payload_output)]), \
                 patch.object(sys, "stderr", StringIO()), \
                 self.assertRaises(SystemExit):
                exchange.main()

    def test_schedule_adjust_skip_forwards_approved_payload_and_prints_result_digest(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            payload = root / "skip.json"
            payload_bytes = json.dumps({
                "version": 1,
                "confirmationReference": "REQ-SKIP-1",
                "reason": "周五公园步行替代椭圆机",
                "action": {
                    "kind": "skip",
                    "scheduleID": "F5CCA9BC-3EC0-54DF-84D8-D56E4AA3F916",
                    "expectedLocalDay": "2026-12-04",
                    "skipReason": "周五公园步行替代",
                    "timeZoneIdentifier": "Asia/Shanghai",
                },
            }, ensure_ascii=False).encode("utf-8")
            payload.write_bytes(payload_bytes)
            digest = exchange.hashlib.sha256(payload_bytes).hexdigest()
            output = root / "out"
            result_bytes = json.dumps({
                "applied": True,
                "kind": "skip",
                "confirmationReference": "REQ-SKIP-1",
                "schedules": [{
                    "scheduleID": "F5CCA9BC-3EC0-54DF-84D8-D56E4AA3F916",
                    "templateName": "椭圆机 · 30分钟",
                    "previousLocalDay": "2026-12-04",
                    "currentLocalDay": "2026-12-04",
                    "timeZoneIdentifier": "Asia/Shanghai",
                    "statusRaw": "skipped",
                    "skipReason": "周五公园步行替代",
                    "dailyAdjustmentCount": 1,
                    "weeklyAdjustmentCounts": [],
                }],
            }, ensure_ascii=False).encode("utf-8")
            result_digest = exchange.hashlib.sha256(result_bytes).hexdigest()

            def device_boundary(arguments, receipt):
                if arguments[:2] == ["copy", "from"]:
                    request = json.loads((output / "request.json").read_text())
                    self.assertEqual(request["operation"], "adjustSchedule")
                    self.assertEqual(request["approvedSHA256"], digest)
                    result = output / "result"
                    result.mkdir()
                    (result / "schedule-adjustment-result.json").write_bytes(result_bytes)
                    (result / "receipt.json").write_text(json.dumps({
                        "requestID": request["id"],
                        "status": "completed",
                        "message": "已跳过 1 项日程，原处方与确认记录保持不变，可随时恢复。",
                    }))
                return {}

            arguments = [
                "xfit-meal-exchange.py", "schedule-adjust",
                "--device", "isolated-device", "--output", str(output),
                "--payload", str(payload), "--approved-sha256", digest,
            ]
            from io import StringIO
            stdout = StringIO()
            with patch.object(sys, "argv", arguments), \
                 patch.object(exchange, "device_command", side_effect=device_boundary), \
                 patch.object(sys, "stdout", stdout):
                exchange.main()
            self.assertIn(f"schedule-adjustment-result.json SHA-256: {result_digest}", stdout.getvalue())
            self.assertIn("已跳过 1 项日程", stdout.getvalue())

    def test_write_requires_exact_fresh_confirmation_digest(self):
        with tempfile.TemporaryDirectory() as folder:
            payload = Path(folder) / "review.json"
            payload.write_text('{"schemaVersion":1}')
            with self.assertRaises(ValueError):
                exchange.checked_payload(payload, None)
            with self.assertRaises(ValueError):
                exchange.checked_payload(payload, "0" * 64)
            expected = exchange.hashlib.sha256(payload.read_bytes()).hexdigest()
            self.assertEqual(exchange.checked_payload(payload, expected), payload.read_bytes())

    def test_export_week_is_exact_seven_civil_days(self):
        self.assertEqual(exchange.week_bounds("2026-09-21"), ("2026-09-21", "2026-09-27"))
        with self.assertRaises(ValueError):
            exchange.week_bounds("2026-02-30")

    def test_photo_materialization_rejects_traversal_before_writing(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaises(ValueError):
                exchange.materialize_photos({"schemaVersion": 1, "meals": [{"photos": [{"attachment": {"relativePath": "../bad.jpg"}, "data": ""}]}]}, Path(folder))
            self.assertEqual(list(Path(folder).iterdir()), [])

    def test_nested_week_photos_materialize_and_reject_duplicate_identity(self):
        data = b"fixture-photo-bytes"
        identity = str(uuid.uuid4())
        name = identity + ".jpg"
        asset = {"attachment": {"id": identity, "relativePath": name,
                 "byteCount": len(data), "sha256": exchange.hashlib.sha256(data).hexdigest()},
                 "data": base64.b64encode(data).decode()}
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder) / "good"
            exchange.materialize_photos({"schemaVersion": 1, "meals": [{"photos": [asset]}]}, output)
            self.assertEqual((output / name).read_bytes(), data)
            with self.assertRaises(ValueError):
                exchange.materialize_photos({"schemaVersion": 1, "meals": [{"photos": [asset, asset]}]}, Path(folder) / "bad")
            self.assertFalse((Path(folder) / "bad").exists())

    def test_retry_cleans_stale_result_directory_before_recopying(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            output = root / "out"
            attempts = {"count": 0}

            def device_boundary(arguments, receipt):
                if arguments[:2] == ["copy", "from"]:
                    attempts["count"] += 1
                    result = output / "result"
                    self.assertFalse(result.exists(), "retry must remove stale result dir before copy")
                    result.mkdir()
                    if attempts["count"] >= 2:
                        request = json.loads((output / "request.json").read_text())
                        (result / "receipt.json").write_text(json.dumps({
                            "requestID": request["id"], "status": "completed", "message": "ok on retry"
                        }))
                return {}

            arguments = ["xfit-meal-exchange.py", "export", "--device", "isolated-device",
                         "--output", str(output), "--week-start", "2026-09-21"]
            with patch.object(sys, "argv", arguments), \
                 patch.object(exchange, "device_command", side_effect=device_boundary), \
                 patch.object(exchange.time, "sleep"):
                exchange.main()
            self.assertEqual(attempts["count"], 2)

    def test_health_bounds_validates_days_and_explicit_range(self):
        anchor = exchange.datetime.date(2026, 12, 6)
        self.assertEqual(exchange.health_bounds(today=anchor), ("2026-11-23", "2026-12-06"))
        self.assertEqual(exchange.health_bounds(days=7, today=anchor), ("2026-11-30", "2026-12-06"))
        self.assertEqual(
            exchange.health_bounds(start_day="2026-12-01", end_day="2026-12-06"),
            ("2026-12-01", "2026-12-06"),
        )
        for kwargs in [
            {"start_day": "2026-12-01"},
            {"end_day": "2026-12-06"},
            {"start_day": "2026-12-01", "end_day": "2026-12-06", "days": 7},
            {"start_day": "2026-12-06", "end_day": "2026-12-04"},
            {"start_day": "2026-01-01", "end_day": "2026-04-05"},
            {"days": 0, "today": anchor},
            {"days": 91, "today": anchor},
        ]:
            with self.subTest(kwargs=kwargs), self.assertRaises(ValueError):
                exchange.health_bounds(**kwargs)

    def test_health_export_command_sends_exportHealth_and_prints_snapshot_digest(self):
        from io import StringIO
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder) / "health-out"
            snapshot_bytes = b'{"schemaVersion":1,"dailySummaries":[{"localDay":"2026-12-04","steps":12345}],"workouts":[]}'
            snapshot_digest = exchange.hashlib.sha256(snapshot_bytes).hexdigest()

            def device_boundary(arguments, receipt):
                if arguments[:2] == ["copy", "from"]:
                    request = json.loads((output / "request.json").read_text())
                    self.assertEqual(request["operation"], "exportHealth")
                    self.assertEqual(request["startLocalDay"], "2026-12-01")
                    self.assertEqual(request["endLocalDay"], "2026-12-06")
                    self.assertNotIn("payloadFileName", request)
                    result = output / "result"
                    result.mkdir()
                    (result / "health-snapshot.json").write_bytes(snapshot_bytes)
                    (result / "receipt.json").write_text(json.dumps({
                        "requestID": request["id"],
                        "status": "completed",
                        "message": "已导出 6 天健康摘要"
                    }))
                return {}

            stdout = StringIO()
            arguments = [
                "xfit-meal-exchange.py", "health-export",
                "--device", "isolated-device", "--output", str(output),
                "--start-day", "2026-12-01", "--end-day", "2026-12-06",
            ]
            with patch.object(sys, "argv", arguments), \
                 patch.object(exchange, "device_command", side_effect=device_boundary), \
                 patch.object(sys, "stdout", stdout):
                exchange.main()
            self.assertIn(f"health-snapshot.json SHA-256: {snapshot_digest}", stdout.getvalue())


if __name__ == "__main__":
    unittest.main()
