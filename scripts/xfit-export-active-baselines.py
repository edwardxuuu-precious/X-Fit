#!/usr/bin/env python3
"""Read-only export of active per-exercise strength baselines indexed by UUID.

Reuses xfit-read-workout-notes.py's read-only SwiftData SQLite and JSON backup loaders.
Never writes to the phone, SQLite store, or source backup.
"""
import argparse
import datetime as dt
import importlib.util
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SINCE_DAYS = 42
DEFAULT_HISTORY_LIMIT = 3


def _load_notes_module():
    spec = importlib.util.spec_from_file_location(
        "xfit_workout_notes_reader",
        ROOT / "scripts/xfit-read-workout-notes.py",
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


NOTES = _load_notes_module()


def _distinct_sides(sets, field):
    vals = []
    for item in sets:
        side = item.get(field) or "unknown"
        if side not in vals:
            vals.append(side)
    return vals


def extract_baselines(
    dataset,
    *,
    since_days=DEFAULT_SINCE_DAYS,
    include_all=False,
    within_window_only=False,
    exercise_ids=None,
    muscle_groups=None,
    history_limit=DEFAULT_HISTORY_LIMIT,
):
    if history_limit < 1:
        raise ValueError("history_limit 须至少为 1")
    wanted_ids = {
        NOTES.normalize_uuid(e)
        for e in (exercise_ids or [])
        if NOTES.normalize_uuid(e)
    }
    wanted_groups = [
        g.strip().lower()
        for g in (muscle_groups or [])
        if isinstance(g, str) and g.strip()
    ]

    sessions_by_id = {s["id"]: s for s in dataset["sessions"] if s.get("id")}
    logs_by_se = {}
    for log in dataset["setLogs"]:
        logs_by_se.setdefault(log["sessionExerciseID"], []).append(log)

    completed_sessions = [s for s in dataset["sessions"] if s.get("status") == "completed"]
    latest_completed_day = max(
        (s["trainingLocalDay"] for s in completed_sessions if s.get("trainingLocalDay")),
        default=None,
    )

    cutoff_day = None
    if not include_all and latest_completed_day and since_days is not None and since_days > 0:
        anchor = dt.date.fromisoformat(latest_completed_day)
        cutoff_day = (anchor - dt.timedelta(days=since_days)).isoformat()

    grouped = {}
    for se in dataset["sessionExercises"]:
        ex_id = se.get("exerciseID")
        if not ex_id:
            continue
        if wanted_ids and ex_id not in wanted_ids:
            continue
        session = sessions_by_id.get(se.get("sessionID"))
        if not session or session.get("status") != "completed":
            continue

        working_sets, warmup_count = NOTES.summarize_sets(logs_by_se.get(se["id"], []))
        if not working_sets:
            continue

        origin, owner_text = NOTES.classify_note_origin(se.get("performanceNotes") or "")
        entry = {
            "sessionID": session["id"],
            "sessionExerciseID": se["id"],
            "sessionTitle": session.get("templateName") or "",
            "trainingLocalDay": session.get("trainingLocalDay") or "",
            "startedAtLocal": session.get("startedAtLocal"),
            "order": se.get("order", 0),
            "exerciseName": se.get("exerciseName") or "",
            "muscleGroup": se.get("muscleGroup") or "",
            "equipment": se.get("equipment") or "",
            "volumeUnit": se.get("volumeUnit") or "kilogram",
            "feeling": se.get("feeling"),
            "warmupSetCount": warmup_count,
            "workingSets": working_sets,
            "setsCompact": NOTES.format_sets_compact(working_sets, se.get("volumeUnit") or "kilogram"),
            "weightSides": _distinct_sides(working_sets, "weightSide"),
            "repsSides": _distinct_sides(working_sets, "repsSide"),
            "ownerNote": owner_text if origin == "owner" else None,
            "_sortKey": NOTES.session_sort_key(session),
        }
        grouped.setdefault(ex_id, []).append(entry)

    baselines = []
    for ex_id, entries in grouped.items():
        entries.sort(key=lambda item: (item["_sortKey"], item["order"]), reverse=True)
        in_window = [
            e for e in entries
            if not cutoff_day or (e["trainingLocalDay"] and e["trainingLocalDay"] >= cutoff_day)
        ]
        if within_window_only and not in_window:
            continue
        selected = in_window if in_window else entries
        latest = selected[0]
        if wanted_groups:
            mg_lower = (latest["muscleGroup"] or "").lower()
            if not any(wg in mg_lower for wg in wanted_groups):
                continue
        recent = []
        for item in selected[:history_limit]:
            cleaned = {k: v for k, v in item.items() if k != "_sortKey"}
            recent.append(cleaned)

        baselines.append(
            {
                "exerciseID": ex_id,
                "exerciseName": latest["exerciseName"],
                "muscleGroup": latest["muscleGroup"],
                "equipment": latest["equipment"],
                "volumeUnit": latest["volumeUnit"],
                "withinWindow": bool(in_window),
                "totalCompletedSessions": len(entries),
                "latestTrainingDay": latest["trainingLocalDay"],
                "latestSessionID": latest["sessionID"],
                "latestSessionExerciseID": latest["sessionExerciseID"],
                "latestSessionTitle": latest["sessionTitle"],
                "latestSetsCompact": latest["setsCompact"],
                "latestWorkingSets": latest["workingSets"],
                "latestWeightSides": latest["weightSides"],
                "latestRepsSides": latest["repsSides"],
                "latestFeeling": latest["feeling"],
                "latestOwnerNote": latest["ownerNote"],
                "recentSessions": recent,
            }
        )

    baselines.sort(key=lambda b: (b["muscleGroup"], b["exerciseName"], b["exerciseID"]))

    return {
        "sourceKind": dataset["sourceKind"],
        "sourcePath": dataset["sourcePath"],
        "exportedAt": dataset.get("exportedAt"),
        "latestCompletedTrainingDay": latest_completed_day,
        "windowCutoffDay": cutoff_day,
        "summary": {
            "totalExercises": len(baselines),
            "withinWindowCount": sum(1 for b in baselines if b["withinWindow"]),
            "outsideWindowFallbackCount": sum(1 for b in baselines if not b["withinWindow"]),
        },
        "exercises": baselines,
    }


def render_markdown(report):
    lines = [
        "# X-Fit 最新力量基线只读索引（按 UUID）",
        "",
        f"- 来源类型：`{report['sourceKind']}`",
        f"- 来源路径：`{report['sourcePath']}`",
        f"- 最新已完成训练日：`{report['latestCompletedTrainingDay'] or '无'}`（基线窗口起点：`{report['windowCutoffDay'] or '全量'}`）",
        (
            f"- 汇总：共 **{report['summary']['totalExercises']}** 个动作有已完成工作组"
            f"（窗口内 {report['summary']['withinWindowCount']}，超窗回退 {report['summary']['outsideWindowFallbackCount']}）"
        ),
        "",
    ]
    if not report["exercises"]:
        lines.append("当前筛选范围内无已完成工作组记录。")
        return "\n".join(lines) + "\n"

    lines.append("| 部位 | 动作（器械） | 最新日期 | 最近完成工作组 | 侧别（重/次） | 窗内 | UUID |")
    lines.append("|---|---|---|---|---|---|---|")
    for item in report["exercises"]:
        equip = item["equipment"] or "未记器械"
        sides = f"{'/'.join(item['latestWeightSides'])} / {'/'.join(item['latestRepsSides'])}"
        in_win = "是" if item["withinWindow"] else "超窗"
        note_tag = f"（注：{item['latestOwnerNote'].replace(chr(10), ' ')}）" if item["latestOwnerNote"] else ""
        compact = (item["latestSetsCompact"] + note_tag).replace("|", "\\|")
        lines.append(
            f"| {item['muscleGroup'] or '未分类'} | {item['exerciseName']}（{equip}） | {item['latestTrainingDay']} "
            f"| {compact} | {sides} | {in_win} | `{item['exerciseID']}` |"
        )
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--store", type=Path, help="只读 SQLite 路径（default.store）")
    source.add_argument("--backup", type=Path, help="DataExportService 导出的完整 JSON 备份路径")
    source.add_argument("--latest-local-snapshot", action="store_true", help="自动选用本地最新手机只读快照")
    parser.add_argument("--since-days", type=int, default=DEFAULT_SINCE_DAYS, help="近 N 天基线窗口（默认 42 天）")
    parser.add_argument("--include-all", action="store_true", help="忽略时间窗，按全量最新完成记录导出")
    parser.add_argument("--within-window-only", action="store_true", help="仅保留时间窗内有已完成记录的动作，过滤超窗老动作")
    parser.add_argument("--muscle-group", nargs="*", help="按肌群关键词过滤（支持空格或逗号分隔，如 胸部,背部,肩部,核心）")
    parser.add_argument("--exercise-ids", nargs="*", help="仅导出指定动作 UUID（支持空格或逗号分隔）")
    parser.add_argument("--history-limit", type=int, default=DEFAULT_HISTORY_LIMIT, help="每个动作保留最近几次完成记录（默认 3）")
    parser.add_argument("--format", choices=("markdown", "json"), default="markdown", help="标准输出格式")
    parser.add_argument("--json-output", type=Path, help="另存 JSON 报告路径")
    args = parser.parse_args()

    if args.store:
        dataset = NOTES.load_from_sqlite(args.store)
    elif args.backup:
        dataset = NOTES.load_from_backup_json(args.backup)
    else:
        dataset = NOTES.load_from_sqlite(NOTES.find_latest_local_snapshot_store())

    ex_ids = []
    for raw in args.exercise_ids or []:
        ex_ids.extend(token.strip() for token in raw.split(",") if token.strip())

    groups = []
    for raw in args.muscle_group or []:
        groups.extend(token.strip() for token in raw.split(",") if token.strip())

    report = extract_baselines(
        dataset,
        since_days=args.since_days,
        include_all=args.include_all,
        within_window_only=args.within_window_only,
        exercise_ids=ex_ids or None,
        muscle_groups=groups or None,
        history_limit=args.history_limit,
    )

    if args.json_output:
        args.json_output.parent.mkdir(parents=True, exist_ok=True)
        args.json_output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    if args.format == "json":
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        print(render_markdown(report), end="")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, FileNotFoundError, RuntimeError, OSError) as exc:
        raise SystemExit(str(exc))
