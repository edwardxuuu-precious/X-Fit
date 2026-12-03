#!/usr/bin/env python3
"""Deterministic compiler from validated coach review.json to App ConfirmedDailyTrainingPlanPacket JSON files.

Enforces full xfit-validate-coach-plan.py gates before compiling. Pure local compilation; never writes to phone.
"""
import argparse
import datetime as dt
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import sys
import uuid

ROOT = Path(__file__).resolve().parent.parent
PACKET_UUID_NAMESPACE = uuid.UUID("9D4B5A7E-3F12-4A8C-B1E6-5C8D9A2F4E10")
VALID_VOLUME_UNITS = {"count", "second", "meter", "kilogram", "bodyweight"}
VALID_PLAN_PATTERNS = {"fixed", "pyramidUp", "pyramidDown"}
VALID_SIDES = {"single", "bilateral", "unknown"}
VALID_ACTUAL_DEFAULT_POLICIES = {"blank", "plan", "history"}
DEFAULT_PREFERENCES = ROOT / "docs/training/用户训练偏好.md"
DEFAULT_ARTWORK_CATALOG = ROOT / "FitnessApp/Resources/ExerciseArtworkCatalog.json"


def _load_validator():
    spec = importlib.util.spec_from_file_location("xfit_validator_for_compile", ROOT / "scripts/xfit-validate-coach-plan.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


VALIDATOR = _load_validator()


def _parse_iso_utc(value):
    if not isinstance(value, str) or not value.strip():
        raise ValueError("confirmedAt 须为 ISO8601 UTC 时间字符串（如 2026-12-13T12:00:00Z）")
    raw = value.strip()
    normalized = raw[:-1] + "+00:00" if raw.endswith("Z") else raw
    try:
        parsed = dt.datetime.fromisoformat(normalized)
    except ValueError as exc:
        raise ValueError(f"confirmedAt 时间格式无效：{value}") from exc
    if parsed.tzinfo is None:
        raise ValueError("confirmedAt 必须包含时区（推荐 Z）")
    return parsed.astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _normalize_uuid_strict(value, field_name):
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"{field_name} 须为有效 UUID")
    try:
        return str(uuid.UUID(value.strip())).upper()
    except ValueError as exc:
        raise ValueError(f"{field_name} 不是合法 UUID：{value}") from exc


def _load_session_preferences(preferences_path):
    text = Path(preferences_path).read_text(encoding="utf-8")
    blocks = re.findall(r"<!-- xfit-coach-session-constraints -->\s*```json\s*([\s\S]*?)\s*```", text)
    if len(blocks) != 1:
        raise ValueError("偏好文件须有且只有一个整课机器校验块")
    return json.loads(blocks[0])


def compile_packets(
    plan,
    *,
    preferences,
    catalog_data,
    source_markdown,
    confirmation_reference,
    confirmed_at,
    preference_revision_code,
    notes_context=None,
    baselines_context=None,
    time_zone="Asia/Shanghai",
    require_week=None,
):
    if not isinstance(source_markdown, str) or not source_markdown.strip():
        raise ValueError("sourceMarkdown 不能为空")
    if not isinstance(confirmation_reference, str) or not confirmation_reference.strip():
        raise ValueError("confirmationReference 不能为空（须记录用户明确确认摘要）")
    if not isinstance(preference_revision_code, str) or not preference_revision_code.strip():
        raise ValueError("preferenceRevisionCode 不能为空（如 TP-20261126-11）")

    confirmed_at_utc = _parse_iso_utc(confirmed_at)
    sessions_list = plan.get("sessions") or []
    enforce_week = (len(sessions_list) > 1) if require_week is None else bool(require_week)

    validation = VALIDATOR.validate(
        plan,
        preferences,
        notes_context=notes_context,
        require_sequence=True,
        require_week=enforce_week,
        stage="full",
        catalog_data=catalog_data,
        baselines_context=baselines_context,
    )
    if validation["status"] != "PASS_STRUCTURE_ONLY":
        joined = "; ".join(validation.get("errors") or ["未知校验失败"])
        raise ValueError(f"编译前门禁未通过，拒绝生成导入包：{joined}")

    catalog_names_by_id = {}
    for entry in (catalog_data or {}).get("entries", []):
        if isinstance(entry, dict) and isinstance(entry.get("exerciseID"), str):
            names = entry.get("names") or []
            if names and isinstance(names[0], str):
                catalog_names_by_id[entry["exerciseID"].strip().upper()] = names[0].strip()

    source_sha256 = hashlib.sha256(source_markdown.encode("utf-8")).hexdigest()
    compiled = []

    for session in sessions_list:
        key = session.get("key") or "unknown"
        local_day = session.get("localDay")
        if not isinstance(local_day, str) or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", local_day.strip()):
            raise ValueError(f"{key}：缺少有效 localDay（YYYY-MM-DD）")
        local_day = local_day.strip()
        dt.date.fromisoformat(local_day)

        title = (session.get("title") or "").strip()
        if not title:
            raise ValueError(f"{key}：缺少课次标题 title")
        guidance = (session.get("guidance") or "").strip()
        if not guidance:
            raise ValueError(f"{key}：缺少课次说明 guidance")

        if session.get("packetID"):
            packet_id = _normalize_uuid_strict(session["packetID"], f"{key}.packetID")
        else:
            packet_id = str(
                uuid.uuid5(PACKET_UUID_NAMESPACE, f"packet:{local_day}:{key}:{preference_revision_code.strip()}")
            ).upper()

        exercises_out = []
        for ex_idx, ex in enumerate(session.get("exercises", [])):
            ex_id = _normalize_uuid_strict(ex.get("catalogExerciseID"), f"{key}.exercises[{ex_idx}].catalogExerciseID")
            display_name = (ex.get("displayName") or "").strip()
            if not display_name:
                raise ValueError(f"{key}.exercises[{ex_idx}] 缺少 displayName")
            catalog_name = (ex.get("catalogName") or catalog_names_by_id.get(ex_id) or display_name).strip()
            equipment = (ex.get("equipment") or "未记录").strip()
            volume_unit = (ex.get("volumeUnit") or "kilogram").strip()
            if volume_unit not in VALID_VOLUME_UNITS:
                raise ValueError(f"{key}.{display_name} 的 volumeUnit 无效：{volume_unit}")
            load_guidance = (ex.get("loadGuidance") or "").strip()
            notes_text = (ex.get("notes") or ex.get("task") or "").strip()
            if not load_guidance or not notes_text:
                raise ValueError(f"{key}.{display_name} 缺少 loadGuidance 或 notes/task")

            sets_out = []
            for set_idx, s in enumerate(ex.get("plannedSets", [])):
                if s.get("id"):
                    set_id = _normalize_uuid_strict(s["id"], f"{key}.{display_name}.plannedSets[{set_idx}].id")
                else:
                    set_id = str(
                        uuid.uuid5(PACKET_UUID_NAMESPACE, f"set:{packet_id}:{ex_idx}:{ex_id}:{set_idx}")
                    ).upper()
                weight = float(s.get("weight", 0.0))
                reps = int(s.get("reps", 0))
                if weight < 0 or reps < 1:
                    raise ValueError(f"{key}.{display_name} 第 {set_idx + 1} 组 weight/reps 无效")
                w_side = (s.get("weightSide") or "unknown").strip()
                r_side = (s.get("repsSide") or "bilateral").strip()
                if w_side not in VALID_SIDES or r_side not in VALID_SIDES:
                    raise ValueError(f"{key}.{display_name} 第 {set_idx + 1} 组侧别无效：{w_side}/{r_side}")
                policy = (s.get("actualDefaultPolicyRaw") or "blank").strip()
                if policy not in VALID_ACTUAL_DEFAULT_POLICIES:
                    raise ValueError(f"{key}.{display_name} 第 {set_idx + 1} 组 actualDefaultPolicyRaw 无效：{policy}")

                p = s.get("prescription") or {}
                presc_out = {
                    "label": (p.get("label") or f"工作组{set_idx + 1}").strip(),
                    "repsLower": int(p["repsLower"]),
                    "repsUpper": int(p["repsUpper"]),
                    "restLowerSeconds": int(p["restLowerSeconds"]),
                    "restUpperSeconds": int(p["restUpperSeconds"]),
                }
                if isinstance(p.get("effortCue"), str) and p["effortCue"].strip():
                    presc_out["effortCue"] = p["effortCue"].strip()

                sets_out.append(
                    {
                        "id": set_id,
                        "weight": weight,
                        "reps": reps,
                        "weightSide": w_side,
                        "repsSide": r_side,
                        "actualDefaultPolicyRaw": policy,
                        "prescription": presc_out,
                    }
                )

            ex_out = {
                "catalogExerciseID": ex_id,
                "catalogName": catalog_name,
                "equipment": equipment,
                "volumeUnit": volume_unit,
                "displayName": display_name,
                "loadGuidance": load_guidance,
                "notes": notes_text,
                "plannedSets": sets_out,
            }
            plan_pattern = ex.get("planPattern")
            if plan_pattern is not None:
                if plan_pattern not in VALID_PLAN_PATTERNS:
                    raise ValueError(f"{key}.{display_name} 的 planPattern 无效：{plan_pattern}")
                ex_out["planPattern"] = plan_pattern
            exercises_out.append(ex_out)

        packet = {
            "version": 1,
            "id": packet_id,
            "localDay": local_day,
            "timeZoneIdentifier": (session.get("timeZoneIdentifier") or time_zone).strip(),
            "title": title,
            "preferenceRevisionCode": preference_revision_code.strip(),
            "confirmedAt": confirmed_at_utc,
            "confirmationReference": confirmation_reference.strip(),
            "sourceMarkdown": source_markdown,
            "sourceSHA256": source_sha256,
            "guidance": guidance,
            "exercises": exercises_out,
        }
        if isinstance(session.get("actualPrefillConfirmationReference"), str) and session["actualPrefillConfirmationReference"].strip():
            packet["actualPrefillConfirmationReference"] = session["actualPrefillConfirmationReference"].strip()
        if isinstance(session.get("replacement"), dict):
            rep = session["replacement"]
            packet["replacement"] = {
                "scheduleID": _normalize_uuid_strict(rep.get("scheduleID"), f"{key}.replacement.scheduleID"),
                "packetSHA256": str(rep.get("packetSHA256") or "").strip().lower(),
            }
            if not re.fullmatch(r"[0-9a-f]{64}", packet["replacement"]["packetSHA256"]):
                raise ValueError(f"{key}.replacement.packetSHA256 须为 64 位小写十六进制 SHA256")

        serialized = json.dumps(packet, ensure_ascii=False, indent=2) + "\n"
        packet_sha = hashlib.sha256(serialized.encode("utf-8")).hexdigest()
        compiled.append(
            {
                "key": key,
                "localDay": local_day,
                "title": title,
                "packetID": packet_id,
                "packetSHA256": packet_sha,
                "exerciseCount": len(exercises_out),
                "setCount": sum(len(item["plannedSets"]) for item in exercises_out),
                "packet": packet,
                "serialized": serialized,
            }
        )

    manifest = {
        "compilerVersion": "xfit-compile-plan-packets-v1",
        "preferenceRevisionCode": preference_revision_code.strip(),
        "confirmedAt": confirmed_at_utc,
        "confirmationReference": confirmation_reference.strip(),
        "sourceSHA256": source_sha256,
        "validationStatus": validation["status"],
        "phoneWriteAuthorized": False,
        "packets": [
            {
                "key": c["key"],
                "localDay": c["localDay"],
                "title": c["title"],
                "packetID": c["packetID"],
                "packetSHA256": c["packetSHA256"],
                "exerciseCount": c["exerciseCount"],
                "setCount": c["setCount"],
                "filename": f"{c['localDay']}-packet.json",
            }
            for c in compiled
        ],
    }
    return compiled, manifest, validation


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("review", type=Path, help="已通过校验的 review.json 路径")
    parser.add_argument("--source-markdown", type=Path, required=True, help="对应完整确认方案 plan.md 路径")
    parser.add_argument("--confirmation-reference", required=True, help="本人确认摘要与需求编号")
    parser.add_argument("--confirmed-at", required=True, help="确认时间 ISO8601（如 2026-12-13T12:00:00Z）")
    parser.add_argument("--preference-revision-code", required=True, help="App 运行偏好版本（如 TP-20261126-11）")
    parser.add_argument("--output-dir", type=Path, required=True, help="输出 packet.json 与 packet-manifest.json 的目录")
    parser.add_argument("--preferences", type=Path, default=DEFAULT_PREFERENCES, help="用户训练偏好文档路径")
    parser.add_argument("--artwork-catalog", type=Path, default=DEFAULT_ARTWORK_CATALOG, help="动作配图目录 JSON 路径")
    parser.add_argument("--notes-context", type=Path, help="备注上下文 JSON（支持 context-bundle.json）")
    parser.add_argument("--baselines-context", type=Path, help="基线上下文 JSON（支持 context-bundle.json）")
    parser.add_argument("--time-zone", default="Asia/Shanghai", help="默认时区标识")
    parser.add_argument("--overwrite", action="store_true", help="允许覆盖目标目录中已存在的同名包")
    args = parser.parse_args()

    plan = json.loads(args.review.read_text(encoding="utf-8"))
    source_md = args.source_markdown.read_text(encoding="utf-8")
    preferences = _load_session_preferences(args.preferences)
    catalog_data = json.loads(args.artwork_catalog.read_text(encoding="utf-8"))
    notes_ctx = json.loads(args.notes_context.read_text(encoding="utf-8")) if args.notes_context else None
    baselines_ctx = json.loads(args.baselines_context.read_text(encoding="utf-8")) if args.baselines_context else None

    compiled, manifest, _ = compile_packets(
        plan,
        preferences=preferences,
        catalog_data=catalog_data,
        source_markdown=source_md,
        confirmation_reference=args.confirmation_reference,
        confirmed_at=args.confirmed_at,
        preference_revision_code=args.preference_revision_code,
        notes_context=notes_ctx,
        baselines_context=baselines_ctx,
        time_zone=args.time_zone,
    )

    args.output_dir.mkdir(parents=True, exist_ok=True)
    targets = [(args.output_dir / f"{c['localDay']}-packet.json", c["serialized"]) for c in compiled]
    manifest_text = json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"
    targets.append((args.output_dir / "packet-manifest.json", manifest_text))

    if not args.overwrite:
        existing = [str(path) for path, _ in targets if path.exists()]
        if existing:
            raise SystemExit(f"目标文件已存在（如需覆盖请显式加 --overwrite）：{', '.join(existing)}")

    for path, content in targets:
        path.write_text(content, encoding="utf-8")

    print(manifest_text, end="")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, KeyError, FileNotFoundError, OSError) as exc:
        raise SystemExit(str(exc))
