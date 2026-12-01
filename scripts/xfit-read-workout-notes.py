#!/usr/bin/env python3
"""Read-only extraction of X-Fit workout exercise/session notes and completed sets for AI coaching.

Supports both SwiftData SQLite stores (default.store) and DataExportService JSON backups.
Never writes to the phone, SQLite store, or backup file.
"""
import argparse
from contextlib import closing
import datetime as dt
import json
import math
from pathlib import Path
import re
import sqlite3
import struct
import sys
import uuid
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parent.parent
APPLE_EPOCH_OFFSET = 978307200.0
DEFAULT_TZ = "Asia/Shanghai"
DEFAULT_SINCE_DAYS = 90
DEFAULT_SESSION_PENDING_DAYS = 14

SYSTEM_LINE_PREFIXES = (
    "来源 Apple Notes",
    "来源Notes",
    "来源：Apple Notes",
    "来源：http",
    "原Notes名：",
    "原Notes未",
    "原Notes注明",
    "原 Notes 未记录重量",
    "原 Notes 第",
    "原记录标注",
    "Notes:",
    "Notes 原名",
    "Notes原名",
    "Notes 原始数字",
    "Notes原",
    "按 Notes 原名保存",
    "按Notes名称原样保留",
    "沿用现有历史动作条目",
    "动作库中存在同名条目",
    "本人确认动作更正为",
    "本人确认按 Notes 同步实际",
    "本人确认站姿反向飞鸟",
    "斜杠表示末组递减组",
    "末组原记录为",
    "第 1 组原记录为",
    "辅助引体：数字是辅助重量",
    "名称待审核",
    "名称/器械待审核",
    "第二组经本人确认为",
    "openGym结合说明：",
)

SYSTEM_LINE_REGEXES = (
    re.compile(r"^本人\d{4}-\d{2}-\d{2}确认.*Notes"),
    re.compile(r"^[A-Z][a-z]{2}\s*\d{1,2}\s+\d{4}\s+Notes\b"),
)

SIGNAL_RULES = (
    (
        "load_adjustment",
        re.compile(
            r"(下次|下周|下下周|基准|起始量?|起步).*(加|减|\+|-|\d)|"
            r"热身.*(开始|加|减|从\s*\d|kg|公斤)|"
            r"(可以加|可加|可减|可\+|单边减|单边加|增重|减重|降重|直接尝试|尝试\s*\d|保守)",
            re.IGNORECASE,
        ),
    ),
    (
        "safety_or_discomfort",
        re.compile(
            r"(疼|痛|不适|不舒服|拉伤|网球肘|lower\s*back|下腰|压力积累|代偿|失稳|难以保持动作完整性|不在疼痛位置)",
            re.IGNORECASE,
        ),
    ),
    (
        "rest_or_fatigue",
        re.compile(r"(休息|组建休息|组间休息|握力|很累|乏力|疲劳|上限|太消耗)"),
    ),
    (
        "technique_or_setup",
        re.compile(r"(手肘|顶髋|脚跟|站姿|45度|要领|幅度|控制|感受|正反手|手臂要直|手要伸直|会滑|撑着)"),
    ),
    (
        "equipment_or_unit",
        re.compile(
            r"(弹力带|黑色|助力带|单边|双边|单只|每侧|每边|显示值|总负重|杠铃总重|记录错了|自重|附加负重|\bkg\b|\blb\b)",
            re.IGNORECASE,
        ),
    ),
    (
        "exercise_preference",
        re.compile(r"(不喜欢这个动作|不喜欢|不想做|换动作)"),
    ),
    (
        "app_or_ui_feedback",
        re.compile(r"(ui设计|输入框|太卡|界面|按钮|显示.*区域|\bbug\b)", re.IGNORECASE),
    ),
)


def normalize_uuid(value):
    if value is None:
        return None
    if isinstance(value, (bytes, bytearray)) and len(value) == 16:
        return str(uuid.UUID(bytes=bytes(value))).upper()
    text = str(value).strip()
    if not text:
        return None
    try:
        return str(uuid.UUID(text)).upper()
    except ValueError:
        return text.upper()


def zone_or_default(tz_name):
    if tz_name:
        try:
            return ZoneInfo(tz_name)
        except Exception:
            pass
    return ZoneInfo(DEFAULT_TZ)


def decode_apple_timestamp(value):
    if value is None:
        return None
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        if not math.isfinite(value):
            return None
        return float(value) + APPLE_EPOCH_OFFSET
    if isinstance(value, str):
        text = value.strip()
        if not text:
            return None
        if text.isdigit():
            bits = int(text)
            if 0 <= bits < (1 << 64):
                seconds = struct.unpack("!d", struct.pack("!Q", bits))[0]
                if math.isfinite(seconds):
                    return seconds + APPLE_EPOCH_OFFSET
        iso_text = text[:-1] + "+00:00" if text.endswith("Z") else text
        try:
            parsed = dt.datetime.fromisoformat(iso_text)
            if parsed.tzinfo is None:
                parsed = parsed.replace(tzinfo=dt.timezone.utc)
            return parsed.timestamp()
        except ValueError:
            return None
    return None


def format_local_datetime(unix_ts, tz_name):
    if unix_ts is None:
        return None
    return dt.datetime.fromtimestamp(unix_ts, tz=zone_or_default(tz_name)).isoformat()


def derive_local_day(training_local_day, unix_ts, tz_name):
    if isinstance(training_local_day, str) and re.fullmatch(r"\d{4}-\d{2}-\d{2}", training_local_day.strip()):
        return training_local_day.strip()
    if unix_ts is None:
        return None
    return dt.datetime.fromtimestamp(unix_ts, tz=zone_or_default(tz_name)).strftime("%Y-%m-%d")


def is_system_line(line):
    stripped = line.strip()
    if not stripped:
        return True
    if any(stripped.startswith(prefix) for prefix in SYSTEM_LINE_PREFIXES):
        return True
    return any(pattern.search(stripped) for pattern in SYSTEM_LINE_REGEXES)


def classify_note_origin(text):
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    if not lines:
        return "empty", ""
    owner_lines = [line for line in lines if not is_system_line(line)]
    if not owner_lines:
        return "system_import", ""
    return "owner", "\n".join(owner_lines)


def detect_signal_hints(text):
    return [name for name, pattern in SIGNAL_RULES if pattern.search(text)]


def clean_number(value):
    if value is None or isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, float):
        if not math.isfinite(value):
            return None
        return int(value) if value.is_integer() else round(value, 4)
    return None


def load_from_sqlite(store_path):
    store = Path(store_path)
    if not store.exists():
        raise FileNotFoundError(f"SQLite store not found: {store}")
    with closing(sqlite3.connect(store.resolve().as_uri() + "?mode=ro", uri=True)) as db:
        check = db.execute("PRAGMA quick_check").fetchone()
        if not check or check[0] != "ok":
            raise RuntimeError(f"SQLite integrity check failed for {store}: {check}")

        def cols(table):
            return {row[1] for row in db.execute(f'PRAGMA table_info("{table}")')}

        def select_rows(table, wanted):
            available = cols(table)
            exprs = [f'"{c}"' if c in available else f'NULL AS "{c}"' for c in wanted]
            cursor = db.execute(f'SELECT {", ".join(exprs)} FROM "{table}"')
            return [dict(zip(wanted, row)) for row in cursor.fetchall()]

        exercise_equip = {}
        for row in select_rows("ZEXERCISE", ["ZID", "ZEQUIPMENT"]):
            ex_id = normalize_uuid(row["ZID"])
            if ex_id and row["ZEQUIPMENT"]:
                exercise_equip[ex_id] = str(row["ZEQUIPMENT"]).strip()

        sessions = []
        for row in select_rows(
            "ZWORKOUTSESSION",
            [
                "ZID",
                "ZTEMPLATENAME",
                "ZSTATUSRAW",
                "ZTRAININGLOCALDAY",
                "ZTRAININGTIMEZONEIDENTIFIER",
                "ZSTARTEDAT",
                "ZCOMPLETEDAT",
                "ZNOTES",
            ],
        ):
            tz_name = row["ZTRAININGTIMEZONEIDENTIFIER"] or DEFAULT_TZ
            started_ts = decode_apple_timestamp(row["ZSTARTEDAT"])
            completed_ts = decode_apple_timestamp(row["ZCOMPLETEDAT"])
            sessions.append(
                {
                    "id": normalize_uuid(row["ZID"]),
                    "templateName": (row["ZTEMPLATENAME"] or "").strip(),
                    "status": (row["ZSTATUSRAW"] or "").strip(),
                    "trainingLocalDay": derive_local_day(row["ZTRAININGLOCALDAY"], started_ts, tz_name),
                    "timeZone": tz_name,
                    "startedAtTs": started_ts,
                    "startedAtLocal": format_local_datetime(started_ts, tz_name),
                    "completedAtLocal": format_local_datetime(completed_ts, tz_name),
                    "notes": row["ZNOTES"] or "",
                }
            )

        session_exercises = []
        for row in select_rows(
            "ZSESSIONEXERCISE",
            [
                "ZID",
                "ZSESSIONID",
                "ZEXERCISEID",
                "ZORDER",
                "ZEXERCISENAME",
                "ZMUSCLEGROUP",
                "ZEQUIPMENTSNAPSHOT",
                "ZVOLUMEUNITRAW",
                "ZFEELINGRAW",
                "ZPERFORMANCENOTES",
            ],
        ):
            ex_id = normalize_uuid(row["ZEXERCISEID"])
            equip = (row["ZEQUIPMENTSNAPSHOT"] or "").strip() or exercise_equip.get(ex_id, "")
            session_exercises.append(
                {
                    "id": normalize_uuid(row["ZID"]),
                    "sessionID": normalize_uuid(row["ZSESSIONID"]),
                    "exerciseID": ex_id,
                    "order": row["ZORDER"] if row["ZORDER"] is not None else 0,
                    "exerciseName": (row["ZEXERCISENAME"] or "").strip(),
                    "muscleGroup": (row["ZMUSCLEGROUP"] or "").strip(),
                    "equipment": equip,
                    "volumeUnit": (row["ZVOLUMEUNITRAW"] or "").strip() or "kilogram",
                    "feeling": (row["ZFEELINGRAW"] or "").strip() or None,
                    "performanceNotes": row["ZPERFORMANCENOTES"] or "",
                }
            )

        set_logs = []
        for row in select_rows(
            "ZSETLOG",
            [
                "ZID",
                "ZSESSIONID",
                "ZSESSIONEXERCISEID",
                "ZEXERCISEID",
                "ZSETNUMBER",
                "ZACTUALWEIGHT",
                "ZACTUALREPS",
                "ZISCOMPLETED",
                "ZISWARMUP",
                "ZACTUALWEIGHTISBLANK",
                "ZACTUALWEIGHTSIDERAW",
                "ZACTUALREPSSIDERAW",
                "ZACTUALBANDRESISTANCE",
                "ZRIR",
                "ZISPRTEST",
                "ZREDUCTIONORDER",
            ],
        ):
            set_logs.append(
                {
                    "id": normalize_uuid(row["ZID"]),
                    "sessionID": normalize_uuid(row["ZSESSIONID"]),
                    "sessionExerciseID": normalize_uuid(row["ZSESSIONEXERCISEID"]),
                    "exerciseID": normalize_uuid(row["ZEXERCISEID"]),
                    "setNumber": row["ZSETNUMBER"] if row["ZSETNUMBER"] is not None else 0,
                    "actualWeight": None if row["ZACTUALWEIGHTISBLANK"] else clean_number(row["ZACTUALWEIGHT"]),
                    "actualReps": clean_number(row["ZACTUALREPS"]),
                    "isCompleted": bool(row["ZISCOMPLETED"]),
                    "isWarmup": bool(row["ZISWARMUP"]),
                    "weightSide": (row["ZACTUALWEIGHTSIDERAW"] or "").strip() or None,
                    "repsSide": (row["ZACTUALREPSSIDERAW"] or "").strip() or None,
                    "bandResistance": (row["ZACTUALBANDRESISTANCE"] or "").strip() or None,
                    "rir": clean_number(row["ZRIR"]),
                    "isPRTest": bool(row["ZISPRTEST"]) if row["ZISPRTEST"] is not None else False,
                    "isReduced": row["ZREDUCTIONORDER"] is not None,
                }
            )

    return {
        "sourceKind": "sqlite_store",
        "sourcePath": str(store.resolve()),
        "exportedAt": None,
        "sessions": sessions,
        "sessionExercises": session_exercises,
        "setLogs": set_logs,
    }


def load_from_backup_json(backup_path):
    backup_file = Path(backup_path)
    if not backup_file.exists():
        raise FileNotFoundError(f"Backup JSON not found: {backup_file}")
    payload = json.loads(backup_file.read_text(encoding="utf-8"))
    if not isinstance(payload, dict) or "sessions" not in payload or "sessionExercises" not in payload:
        raise ValueError(f"Not a valid X-Fit backup JSON: {backup_file}")

    exercise_equip = {}
    for item in payload.get("exercises", []):
        ex_id = normalize_uuid(item.get("id"))
        if ex_id and item.get("equipment"):
            exercise_equip[ex_id] = str(item["equipment"]).strip()

    sessions = []
    for item in payload.get("sessions", []):
        tz_name = item.get("trainingTimeZoneIdentifier") or DEFAULT_TZ
        started_ts = decode_apple_timestamp(item.get("startedAt"))
        completed_ts = decode_apple_timestamp(item.get("completedAt"))
        sessions.append(
            {
                "id": normalize_uuid(item.get("id")),
                "templateName": (item.get("templateName") or "").strip(),
                "status": (item.get("statusRaw") or "").strip(),
                "trainingLocalDay": derive_local_day(item.get("trainingLocalDay"), started_ts, tz_name),
                "timeZone": tz_name,
                "startedAtTs": started_ts,
                "startedAtLocal": format_local_datetime(started_ts, tz_name),
                "completedAtLocal": format_local_datetime(completed_ts, tz_name),
                "notes": item.get("notes") or "",
            }
        )

    session_exercises = []
    for item in payload.get("sessionExercises", []):
        ex_id = normalize_uuid(item.get("exerciseID"))
        equip = (item.get("equipmentSnapshot") or "").strip() or exercise_equip.get(ex_id, "")
        session_exercises.append(
            {
                "id": normalize_uuid(item.get("id")),
                "sessionID": normalize_uuid(item.get("sessionID")),
                "exerciseID": ex_id,
                "order": item.get("order") if item.get("order") is not None else 0,
                "exerciseName": (item.get("exerciseName") or "").strip(),
                "muscleGroup": (item.get("muscleGroup") or "").strip(),
                "equipment": equip,
                "volumeUnit": (item.get("volumeUnitRaw") or "").strip() or "kilogram",
                "feeling": (item.get("feelingRaw") or "").strip() or None,
                "performanceNotes": item.get("performanceNotes") or "",
            }
        )

    set_logs = []
    for item in payload.get("setLogs", []):
        is_blank = bool(item.get("actualWeightIsBlank"))
        set_logs.append(
            {
                "id": normalize_uuid(item.get("id")),
                "sessionID": normalize_uuid(item.get("sessionID")),
                "sessionExerciseID": normalize_uuid(item.get("sessionExerciseID")),
                "exerciseID": normalize_uuid(item.get("exerciseID")),
                "setNumber": item.get("setNumber") if item.get("setNumber") is not None else 0,
                "actualWeight": None if is_blank else clean_number(item.get("actualWeight")),
                "actualReps": clean_number(item.get("actualReps")),
                "isCompleted": bool(item.get("isCompleted")),
                "isWarmup": bool(item.get("isWarmup")),
                "weightSide": (item.get("actualWeightSideRaw") or "").strip() or None,
                "repsSide": (item.get("actualRepsSideRaw") or "").strip() or None,
                "bandResistance": (item.get("actualBandResistance") or "").strip() or None,
                "rir": clean_number(item.get("rir")),
                "isPRTest": bool(item.get("isPRTest")) if item.get("isPRTest") is not None else False,
                "isReduced": item.get("reductionOrder") is not None,
            }
        )

    exported_ts = decode_apple_timestamp(payload.get("exportedAt"))
    return {
        "sourceKind": "backup_json",
        "sourcePath": str(backup_file.resolve()),
        "exportedAt": format_local_datetime(exported_ts, DEFAULT_TZ),
        "sessions": sessions,
        "sessionExercises": session_exercises,
        "setLogs": set_logs,
    }


def load_consumed_keys(path):
    if not path:
        return set()
    raw = json.loads(Path(path).read_text(encoding="utf-8"))
    keys = set()
    items = []
    if isinstance(raw, list):
        items = raw
    elif isinstance(raw, dict):
        if isinstance(raw.get("noteResponses"), list):
            items.extend(raw["noteResponses"])
        if isinstance(raw.get("consumedNoteKeys"), list):
            items.extend(raw["consumedNoteKeys"])
        if isinstance(raw.get("consumed"), list):
            items.extend(raw["consumed"])
    for item in items:
        if isinstance(item, str) and item.strip():
            keys.add(item.strip().upper())
        elif isinstance(item, dict):
            disposition = item.get("disposition")
            if disposition in (None, "applied", "non_prescription"):
                for field, prefix in (
                    ("noteKey", ""),
                    ("sourceSessionExerciseID", "EXERCISE:"),
                    ("sessionExerciseID", "EXERCISE:"),
                    ("sourceSessionID", "SESSION:"),
                    ("sessionID", "SESSION:"),
                ):
                    value = item.get(field)
                    if isinstance(value, str) and value.strip():
                        token = value.strip().upper()
                        keys.add(token if not prefix or token.startswith(prefix) else prefix + token)
    return keys


def session_sort_key(session):
    day = session.get("trainingLocalDay") or "0000-00-00"
    ts = session.get("startedAtTs")
    return (day, ts if ts is not None else -1.0, session.get("id") or "")


def summarize_sets(logs):
    working = []
    warmup_count = 0
    for log in sorted(logs, key=lambda item: (item["setNumber"], item["id"] or "")):
        if log["isReduced"] or not log["isCompleted"]:
            continue
        if log["isWarmup"]:
            warmup_count += 1
            continue
        entry = {
            "setNumber": log["setNumber"],
            "weight": log["actualWeight"],
            "reps": log["actualReps"],
            "weightSide": log["weightSide"],
            "repsSide": log["repsSide"],
        }
        if log["bandResistance"]:
            entry["bandResistance"] = log["bandResistance"]
        if log["isPRTest"]:
            entry["isPRTest"] = True
            if log["rir"] is not None:
                entry["rir"] = log["rir"]
        working.append(entry)
    return working, warmup_count


def extract_notes(
    dataset,
    *,
    since_days=DEFAULT_SINCE_DAYS,
    include_all=False,
    exercise_ids=None,
    consumed_keys=None,
    include_system=False,
    session_pending_days=DEFAULT_SESSION_PENDING_DAYS,
    since_days_explicit=False,
):
    consumed_upper = {k.upper() for k in (consumed_keys or set())}
    wanted_ex_ids = {normalize_uuid(e) for e in (exercise_ids or []) if normalize_uuid(e)}

    sessions_by_id = {s["id"]: s for s in dataset["sessions"] if s.get("id")}
    logs_by_se = {}
    for log in dataset["setLogs"]:
        logs_by_se.setdefault(log["sessionExerciseID"], []).append(log)

    completed_sessions = [s for s in dataset["sessions"] if s["status"] == "completed"]
    latest_completed_day = max(
        (s["trainingLocalDay"] for s in completed_sessions if s.get("trainingLocalDay")),
        default=None,
    )

    cutoff_day = None
    if not include_all and latest_completed_day and since_days is not None:
        if not wanted_ex_ids or since_days_explicit:
            anchor = dt.date.fromisoformat(latest_completed_day)
            cutoff_day = (anchor - dt.timedelta(days=since_days)).isoformat()

    session_pending_cutoff = None
    if latest_completed_day and session_pending_days is not None:
        anchor = dt.date.fromisoformat(latest_completed_day)
        session_pending_cutoff = (anchor - dt.timedelta(days=session_pending_days)).isoformat()

    # Track every completed session per exerciseID to know whether a newer completed
    # session has already superseded an earlier one-time note.
    completed_sessions_by_exercise = {}
    for se in dataset["sessionExercises"]:
        session = sessions_by_id.get(se["sessionID"])
        if not session or session["status"] != "completed" or not se.get("exerciseID"):
            continue
        working, _ = summarize_sets(logs_by_se.get(se["id"], []))
        if not working and not (se["performanceNotes"] or "").strip():
            continue
        completed_sessions_by_exercise.setdefault(se["exerciseID"], []).append(
            (session_sort_key(session), session["trainingLocalDay"], session["id"])
        )
    for entries in completed_sessions_by_exercise.values():
        entries.sort(key=lambda item: item[0])

    pending_notes = []
    historical_owner_notes = []
    consumed_owner_notes = []
    in_progress_notes = []
    system_notes = []
    system_notes_count = 0

    def is_consumed(note_key, raw_id):
        return note_key.upper() in consumed_upper or (raw_id and raw_id.upper() in consumed_upper)

    def within_window(day):
        if cutoff_day is None or not day:
            return True
        return day >= cutoff_day

    # 1. Exercise-level notes
    for se in dataset["sessionExercises"]:
        raw_note = (se.get("performanceNotes") or "").strip()
        if not raw_note:
            continue
        if wanted_ex_ids and se.get("exerciseID") not in wanted_ex_ids:
            continue
        session = sessions_by_id.get(se["sessionID"])
        if not session or session["status"] not in ("completed", "in_progress"):
            continue
        if session["status"] == "completed" and not within_window(session.get("trainingLocalDay")):
            continue

        origin, owner_text = classify_note_origin(raw_note)
        working_sets, warmup_count = summarize_sets(logs_by_se.get(se["id"], []))
        note_key = f"exercise:{se['id']}"
        base_record = {
            "noteKey": note_key,
            "scope": "exercise",
            "sourceOrigin": origin,
            "sessionStatus": session["status"],
            "trainingLocalDay": session["trainingLocalDay"],
            "sessionID": session["id"],
            "sessionTitle": session["templateName"],
            "sessionExerciseID": se["id"],
            "exerciseID": se["exerciseID"],
            "exerciseName": se["exerciseName"],
            "muscleGroup": se["muscleGroup"],
            "equipment": se["equipment"],
            "volumeUnit": se["volumeUnit"],
            "feeling": se["feeling"],
            "noteText": raw_note,
            "ownerText": owner_text if origin == "owner" else "",
            "signalHints": detect_signal_hints(owner_text) if origin == "owner" else [],
            "signalHintsAdvisoryOnly": True,
            "completedWorkingSets": working_sets,
            "warmupSetsCount": warmup_count,
        }

        if origin != "owner":
            system_notes_count += 1
            if include_system:
                system_notes.append(base_record)
            continue

        if session["status"] == "in_progress":
            base_record["lifecycleStatus"] = "in_progress_draft"
            in_progress_notes.append(base_record)
            continue

        current_key = session_sort_key(session)
        newer = [
            {"trainingLocalDay": day, "sessionID": sid}
            for skey, day, sid in completed_sessions_by_exercise.get(se["exerciseID"], [])
            if skey > current_key and sid != session["id"]
        ]
        base_record["newerCompletedSessions"] = newer
        base_record["isLatestCompletedForExercise"] = len(newer) == 0

        if is_consumed(note_key, se["id"]):
            base_record["lifecycleStatus"] = "consumed"
            consumed_owner_notes.append(base_record)
        elif not newer:
            base_record["lifecycleStatus"] = "pending_for_next_plan"
            pending_notes.append(base_record)
        else:
            base_record["lifecycleStatus"] = "historical_reference"
            historical_owner_notes.append(base_record)

    # 2. Session-level notes
    if not wanted_ex_ids:
        for session in dataset["sessions"]:
            raw_note = (session.get("notes") or "").strip()
            if not raw_note or session["status"] not in ("completed", "in_progress"):
                continue
            if session["status"] == "completed" and not within_window(session.get("trainingLocalDay")):
                continue
            origin, owner_text = classify_note_origin(raw_note)
            note_key = f"session:{session['id']}"
            base_record = {
                "noteKey": note_key,
                "scope": "session",
                "sourceOrigin": origin,
                "sessionStatus": session["status"],
                "trainingLocalDay": session["trainingLocalDay"],
                "sessionID": session["id"],
                "sessionTitle": session["templateName"],
                "noteText": raw_note,
                "ownerText": owner_text if origin == "owner" else "",
                "signalHints": detect_signal_hints(owner_text) if origin == "owner" else [],
                "signalHintsAdvisoryOnly": True,
            }
            if origin != "owner":
                system_notes_count += 1
                if include_system:
                    system_notes.append(base_record)
                continue
            if session["status"] == "in_progress":
                base_record["lifecycleStatus"] = "in_progress_draft"
                in_progress_notes.append(base_record)
                continue
            if is_consumed(note_key, session["id"]):
                base_record["lifecycleStatus"] = "consumed"
                consumed_owner_notes.append(base_record)
            elif session_pending_cutoff is None or (session["trainingLocalDay"] or "") >= session_pending_cutoff:
                base_record["lifecycleStatus"] = "pending_for_next_plan"
                pending_notes.append(base_record)
            else:
                base_record["lifecycleStatus"] = "historical_reference"
                historical_owner_notes.append(base_record)

    def note_order(item):
        return (item.get("trainingLocalDay") or "", item.get("sessionID") or "", item.get("noteKey") or "")

    for bucket in (pending_notes, historical_owner_notes, consumed_owner_notes, in_progress_notes, system_notes):
        bucket.sort(key=note_order, reverse=True)

    result = {
        "schemaVersion": 1,
        "readOnly": True,
        "sourceKind": dataset["sourceKind"],
        "sourcePath": dataset["sourcePath"],
        "exportedAt": dataset["exportedAt"],
        "latestCompletedTrainingDay": latest_completed_day,
        "windowCutoffDay": cutoff_day,
        "summary": {
            "completedSessions": len(completed_sessions),
            "pendingOwnerNotes": len(pending_notes),
            "historicalOwnerNotes": len(historical_owner_notes),
            "consumedOwnerNotes": len(consumed_owner_notes),
            "inProgressOwnerNotes": len(in_progress_notes),
            "systemImportNotesFiltered": system_notes_count,
        },
        "pendingNotes": pending_notes,
        "historicalOwnerNotes": historical_owner_notes,
        "consumedOwnerNotes": consumed_owner_notes,
        "inProgressNotes": in_progress_notes,
    }
    if include_system:
        result["systemNotes"] = system_notes
    return result


def format_sets_compact(sets, volume_unit="kilogram"):
    if not sets:
        return "无已完成工作组"
    unit_suffix = {"meter": "m", "second": "s"}.get(volume_unit or "", "")
    parts = []
    for item in sets:
        w = item.get("weight")
        r = item.get("reps")
        band = item.get("bandResistance")
        if band:
            parts.append(f"带{band}×{r}")
        elif volume_unit == "second" and (w is None or w == 0):
            parts.append(f"{r}s")
        elif w is None:
            parts.append(f"空×{r}")
        else:
            parts.append(f"{w}{unit_suffix}×{r}")
    return " / ".join(parts)


def render_markdown(report):
    lines = [
        "# X-Fit 训练备注只读提取报告",
        "",
        f"- 来源类型：`{report['sourceKind']}`",
        f"- 来源路径：`{report['sourcePath']}`",
        f"- 最新已完成训练日：`{report['latestCompletedTrainingDay'] or '无'}`（过滤窗口起点：`{report['windowCutoffDay'] or '全量'}`）",
        (
            f"- 汇总：待处理本人备注 **{report['summary']['pendingOwnerNotes']}** 条，"
            f"历史本人参考备注 {report['summary']['historicalOwnerNotes']} 条，"
            f"已消费 {report['summary']['consumedOwnerNotes']} 条，"
            f"进行中草稿 {report['summary']['inProgressOwnerNotes']} 条，"
            f"已过滤系统导入/更正说明 {report['summary']['systemImportNotesFiltered']} 条"
        ),
        "",
        "## 待处理本人备注（下一次复盘/排课须逐条回应）",
        "",
    ]
    if not report["pendingNotes"]:
        lines.append("当前窗口内无待处理的本人训练备注。")
    else:
        lines.append("| 日期 | 范围/动作 | 已完成工作组与感受 | 备注原文 | 提示标签（仅辅助） | 稳定标识 |")
        lines.append("|---|---|---|---|---|---|")
        for note in report["pendingNotes"]:
            if note["scope"] == "exercise":
                target = f"{note['exerciseName']}（{note['equipment'] or '未记器械'}）"
                perf = f"{format_sets_compact(note['completedWorkingSets'], note.get('volumeUnit'))}；感受={note['feeling'] or '空'}"
            else:
                target = f"整课：{note['sessionTitle']}"
                perf = "整课备注"
            text = note["noteText"].replace("\n", " / ").replace("|", "\\|")
            hints = ", ".join(note["signalHints"]) or "-"
            lines.append(f"| {note['trainingLocalDay']} | {target} | {perf} | {text} | {hints} | `{note['noteKey']}` |")

    if report["historicalOwnerNotes"]:
        lines.extend(["", "## 历史本人参考备注（含要领、口径与已出现新训练的旧备注）", ""])
        lines.append("| 日期 | 范围/动作 | 备注原文 | 提示标签 | 稳定标识 |")
        lines.append("|---|---|---|---|---|")
        for note in report["historicalOwnerNotes"]:
            target = note["exerciseName"] if note["scope"] == "exercise" else f"整课：{note['sessionTitle']}"
            text = note["noteText"].replace("\n", " / ").replace("|", "\\|")
            hints = ", ".join(note["signalHints"]) or "-"
            lines.append(f"| {note['trainingLocalDay']} | {target} | {text} | {hints} | `{note['noteKey']}` |")

    if report["inProgressNotes"]:
        lines.extend(["", "## 进行中训练备注（未结束场次，不作已完成实际）", ""])
        for note in report["inProgressNotes"]:
            target = note["exerciseName"] if note["scope"] == "exercise" else note["sessionTitle"]
            lines.append(f"- `{note['trainingLocalDay']}` {target}：`{note['noteText']}`（`{note['noteKey']}`）")

    return "\n".join(lines) + "\n"


def find_latest_local_snapshot_store():
    candidates = sorted((ROOT / "artifacts/simulator-real-data").glob("*/phone-source/**/default.store"))
    if not candidates:
        raise FileNotFoundError("未找到本地手机快照 default.store；请显式指定 --store 或 --backup。")
    return candidates[-1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--store", type=Path, help="只读 SQLite 路径（default.store）")
    source.add_argument("--backup", type=Path, help="DataExportService 导出的完整 JSON 备份路径")
    source.add_argument(
        "--latest-local-snapshot",
        action="store_true",
        help="读取本地 artifacts/simulator-real-data 下最新只读快照（非实时读手机）",
    )
    parser.add_argument("--since-days", type=int, default=None, help=f"相对最新完成日的回看天数（默认 {DEFAULT_SINCE_DAYS}）")
    parser.add_argument("--all", dest="include_all", action="store_true", help="提取全部历史，不按天数截断")
    parser.add_argument("--exercise-id", action="append", default=[], help="按精确动作 UUID 过滤（可重复）")
    parser.add_argument("--consumed-notes", type=Path, help="已消费备注列表或已确认计划 JSON 路径")
    parser.add_argument("--include-system", action="store_true", help="输出中附加系统导入/更正说明列表")
    parser.add_argument("--format", choices=("json", "markdown"), default="json")
    parser.add_argument("--json-output", type=Path, help="同时保存 JSON 结果到指定路径")
    args = parser.parse_args()

    if args.store:
        dataset = load_from_sqlite(args.store)
    elif args.backup:
        dataset = load_from_backup_json(args.backup)
    else:
        dataset = load_from_sqlite(find_latest_local_snapshot_store())

    since_days = DEFAULT_SINCE_DAYS if args.since_days is None else args.since_days
    consumed = load_consumed_keys(args.consumed_notes)
    report = extract_notes(
        dataset,
        since_days=since_days,
        include_all=args.include_all,
        exercise_ids=args.exercise_id,
        consumed_keys=consumed,
        include_system=args.include_system,
        since_days_explicit=args.since_days is not None,
    )
    if args.latest_local_snapshot:
        report["isLivePhoneRead"] = False

    if args.json_output:
        args.json_output.parent.mkdir(parents=True, exist_ok=True)
        args.json_output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    if args.format == "markdown":
        print(render_markdown(report), end="")
    else:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, KeyError, TypeError, OSError, RuntimeError, sqlite3.Error) as exc:
        raise SystemExit(str(exc))
