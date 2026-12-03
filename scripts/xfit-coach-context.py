#!/usr/bin/env python3
"""Single-call read-only coach context bundler with content-addressed fingerprint caching.

Loads the active constraints, recent 7-day completed training exposure, pending workout notes,
and filtered within-window exercise baselines in a single SQLite/JSON pass.
Never modifies the phone, source SQLite store, or source backup JSON.
"""
import argparse
import datetime as dt
import hashlib
import importlib.util
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
CACHE_SCHEMA_VERSION = "coach-context-v1"
DEFAULT_CONSTRAINTS = ROOT / "docs/training/active-constraints.json"
DEFAULT_CACHE_DIR = ROOT / "outputs/cache/coach-context"
DEFAULT_SINCE_DAYS = 42
DEFAULT_RECENT_DAYS = 7
DEFAULT_BASELINE_LIMIT = 18
_MODULE_CACHE = {}


def _get_notes_module():
    if "notes" not in _MODULE_CACHE:
        spec = importlib.util.spec_from_file_location("xfit_notes_for_ctx", ROOT / "scripts/xfit-read-workout-notes.py")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        _MODULE_CACHE["notes"] = mod
    return _MODULE_CACHE["notes"]


def _get_baselines_module():
    if "baselines" not in _MODULE_CACHE:
        spec = importlib.util.spec_from_file_location("xfit_baselines_for_ctx", ROOT / "scripts/xfit-export-active-baselines.py")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        _MODULE_CACHE["baselines"] = mod
    return _MODULE_CACHE["baselines"]


def _find_latest_local_snapshot_store():
    candidates = sorted((ROOT / "artifacts/simulator-real-data").glob("*/phone-source/**/default.store"))
    if not candidates:
        raise FileNotFoundError("未找到本地手机快照 default.store；请显式指定 --store 或 --backup。")
    return candidates[-1]


def _file_fingerprint(path):
    p = Path(path).resolve()
    if not p.exists():
        return {"path": str(p), "exists": False}
    st = p.stat()
    h = hashlib.sha256()
    chunk = 65536
    with p.open("rb") as f:
        head = f.read(chunk)
        h.update(head)
        if st.st_size > chunk:
            f.seek(max(chunk, st.st_size - chunk))
            h.update(f.read(chunk))
    return {
        "path": str(p),
        "exists": True,
        "size": st.st_size,
        "mtimeNs": st.st_mtime_ns,
        "edgeSha256": h.hexdigest(),
    }


def compute_context_fingerprint(
    source_kind,
    source_path,
    *,
    constraints_path,
    consumed_notes_path,
    since_days,
    recent_days,
    within_window_only,
    muscle_groups,
    exercise_ids,
    baseline_limit,
):
    files = [_file_fingerprint(source_path)]
    if source_kind == "sqlite_store":
        p = Path(source_path).resolve()
        # Only hash -wal (real uncheckpointed writes); never hash -shm (volatile shared-memory index touched on ro opens)
        wal = Path(str(p) + "-wal")
        if wal.exists():
            files.append(_file_fingerprint(wal))
    if constraints_path:
        files.append(_file_fingerprint(constraints_path))
    if consumed_notes_path:
        files.append(_file_fingerprint(consumed_notes_path))

    payload = {
        "schema": CACHE_SCHEMA_VERSION,
        "sourceKind": source_kind,
        "files": files,
        "params": {
            "sinceDays": since_days,
            "recentDays": recent_days,
            "withinWindowOnly": bool(within_window_only),
            "muscleGroups": sorted(muscle_groups or []),
            "exerciseIds": sorted(exercise_ids or []),
            "baselineLimit": baseline_limit,
        },
    }
    raw = json.dumps(payload, ensure_ascii=False, sort_keys=True).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()[:24]


def _extract_recent_exposure(dataset, notes_mod, *, recent_days=DEFAULT_RECENT_DAYS):
    completed = [s for s in dataset["sessions"] if s.get("status") == "completed"]
    latest_day = max((s["trainingLocalDay"] for s in completed if s.get("trainingLocalDay")), default=None)
    if not latest_day:
        return []
    anchor = dt.date.fromisoformat(latest_day)
    cutoff = (anchor - dt.timedelta(days=max(0, recent_days - 1))).isoformat()

    ex_by_session = {}
    for se in dataset["sessionExercises"]:
        ex_by_session.setdefault(se.get("sessionID"), []).append(se)

    logs_by_se = {}
    for log in dataset["setLogs"]:
        logs_by_se.setdefault(log.get("sessionExerciseID"), []).append(log)

    rows = []
    for session in sorted(completed, key=notes_mod.session_sort_key, reverse=True):
        day = session.get("trainingLocalDay") or ""
        if not day or day < cutoff:
            continue
        ses_exercises = ex_by_session.get(session["id"], [])
        total_working = 0
        muscles = []
        for se in sorted(ses_exercises, key=lambda x: x.get("order", 0)):
            working, _ = notes_mod.summarize_sets(logs_by_se.get(se["id"], []))
            total_working += len(working)
            mg = (se.get("muscleGroup") or "").strip()
            if mg and mg not in muscles:
                muscles.append(mg)
        rows.append(
            {
                "trainingLocalDay": day,
                "sessionID": session["id"],
                "title": session.get("templateName") or "未命名训练",
                "exerciseCount": len(ses_exercises),
                "completedWorkingSets": total_working,
                "muscleGroups": muscles,
            }
        )
    return rows


def build_coach_context(
    source_kind,
    source_path,
    *,
    constraints_path=DEFAULT_CONSTRAINTS,
    consumed_notes_path=None,
    since_days=DEFAULT_SINCE_DAYS,
    recent_days=DEFAULT_RECENT_DAYS,
    within_window_only=True,
    muscle_groups=None,
    exercise_ids=None,
    baseline_limit=DEFAULT_BASELINE_LIMIT,
    cache_dir=DEFAULT_CACHE_DIR,
    use_cache=True,
):
    fp = compute_context_fingerprint(
        source_kind,
        source_path,
        constraints_path=constraints_path,
        consumed_notes_path=consumed_notes_path,
        since_days=since_days,
        recent_days=recent_days,
        within_window_only=within_window_only,
        muscle_groups=muscle_groups,
        exercise_ids=exercise_ids,
        baseline_limit=baseline_limit,
    )
    cache_file = Path(cache_dir) / f"{fp}.json" if cache_dir else None

    if use_cache and cache_file and cache_file.exists():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            if isinstance(cached, dict) and cached.get("cacheSchema") == CACHE_SCHEMA_VERSION:
                cached["cache"] = {
                    "hit": True,
                    "fingerprint": fp,
                    "cachePath": str(cache_file.resolve()),
                }
                return cached
        except (OSError, ValueError):
            pass

    notes_mod = _get_notes_module()
    baselines_mod = _get_baselines_module()
    dataset = (
        notes_mod.load_from_sqlite(source_path)
        if source_kind == "sqlite_store"
        else notes_mod.load_from_backup_json(source_path)
    )
    consumed_keys = notes_mod.load_consumed_keys(consumed_notes_path) if consumed_notes_path else set()

    notes_report = notes_mod.extract_notes(
        dataset,
        since_days=90,
        exercise_ids=exercise_ids,
        consumed_keys=consumed_keys,
    )
    baselines_report = baselines_mod.extract_baselines(
        dataset,
        since_days=since_days,
        within_window_only=within_window_only,
        exercise_ids=exercise_ids,
        muscle_groups=muscle_groups,
        history_limit=2,
    )
    # Sort baselines newest-first for high-relevance coaching preview
    baselines_report["exercises"].sort(
        key=lambda b: (b["latestTrainingDay"], b["muscleGroup"], b["exerciseName"]),
        reverse=True,
    )

    constraints_data = None
    if constraints_path and Path(constraints_path).exists():
        constraints_data = json.loads(Path(constraints_path).read_text(encoding="utf-8"))

    cycle_summary = None
    if isinstance(constraints_data, dict) and isinstance(constraints_data.get("activeCycle"), dict):
        cyc = constraints_data["activeCycle"]
        anchor_day_str = notes_report.get("latestCompletedTrainingDay")
        days_remaining = None
        if anchor_day_str and cyc.get("endDate"):
            try:
                days_remaining = (dt.date.fromisoformat(cyc["endDate"]) - dt.date.fromisoformat(anchor_day_str)).days
            except ValueError:
                days_remaining = None
        cycle_summary = {
            "code": cyc.get("code"),
            "startDate": cyc.get("startDate"),
            "endDate": cyc.get("endDate"),
            "reviewDate": cyc.get("reviewDate"),
            "goal": cyc.get("goal"),
            "daysRemainingFromLatestWorkout": days_remaining,
        }

    bundle = {
        "cacheSchema": CACHE_SCHEMA_VERSION,
        "sourceKind": dataset["sourceKind"],
        "sourcePath": dataset["sourcePath"],
        "latestCompletedTrainingDay": notes_report.get("latestCompletedTrainingDay"),
        "activeSnapshot": {
            "snapshotVersion": (constraints_data or {}).get("snapshotVersion"),
            "runtimePreferenceRevision": (constraints_data or {}).get("runtimePreferenceRevision"),
            "activeCycle": cycle_summary,
            "sessionConstraints": (constraints_data or {}).get("sessionConstraints"),
            "weekConstraints": (constraints_data or {}).get("weekConstraints"),
        },
        "recentExposure": _extract_recent_exposure(dataset, notes_mod, recent_days=recent_days),
        "notesContext": {
            "summary": notes_report["summary"],
            "pendingNotes": notes_report["pendingNotes"],
            "inProgressNotes": notes_report["inProgressNotes"],
            "historicalOwnerNotesCount": len(notes_report["historicalOwnerNotes"]),
        },
        "baselinesContext": {
            "windowCutoffDay": baselines_report["windowCutoffDay"],
            "withinWindowOnly": bool(within_window_only),
            "summary": baselines_report["summary"],
            "baselineLimit": baseline_limit,
            "exercises": baselines_report["exercises"],
        },
        "cache": {
            "hit": False,
            "fingerprint": fp,
            "cachePath": str(cache_file.resolve()) if cache_file else None,
        },
    }

    if use_cache and cache_file:
        cache_file.parent.mkdir(parents=True, exist_ok=True)
        cache_file.write_text(json.dumps(bundle, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    return bundle


def render_markdown(bundle):
    snap = bundle.get("activeSnapshot") or {}
    cyc = snap.get("activeCycle") or {}
    cache = bundle.get("cache") or {}
    notes = bundle.get("notesContext") or {}
    bases = bundle.get("baselinesContext") or {}
    limit = bases.get("baselineLimit") or DEFAULT_BASELINE_LIMIT
    all_ex = bases.get("exercises") or []
    shown_ex = all_ex[:limit]

    rem = cyc.get("daysRemainingFromLatestWorkout")
    rem_str = f"（距结束 {rem} 天）" if isinstance(rem, int) else ""
    lines = [
        "# X-Fit 训练教练聚合上下文简报",
        "",
        f"- 证据截止：`{bundle.get('latestCompletedTrainingDay') or '无'}`｜来源：`{bundle.get('sourceKind')}`｜缓存：`{'HIT' if cache.get('hit') else 'MISS'}`（`{cache.get('fingerprint')}`）",
        f"- 当前周期：`{cyc.get('code') or '未知'}`（`{cyc.get('startDate') or '?'}~{cyc.get('endDate') or '?'}`{rem_str}）｜快照：`{snap.get('snapshotVersion') or '未知'}`｜App 偏好：`{snap.get('runtimePreferenceRevision') or '未知'}`",
        "",
        "## 1. 近 7 天已完成训练暴露",
        "",
    ]
    recent = bundle.get("recentExposure") or []
    if not recent:
        lines.append("近 7 天无已完成训练记录。")
    else:
        for row in recent:
            mgs = "/".join(row["muscleGroups"][:5]) or "未分类"
            lines.append(
                f"- `{row['trainingLocalDay']}` **{row['title']}**：{row['exerciseCount']} 动作 / {row['completedWorkingSets']} 完成组（{mgs}）"
            )

    lines.extend(["", "## 2. 待处理本人备注（排课/复盘必回应）", ""])
    pending = notes.get("pendingNotes") or []
    if not pending:
        lines.append("当前无待处理本人备注。")
    else:
        for item in pending:
            target = item.get("exerciseName") if item.get("scope") == "exercise" else f"整课：{item.get('sessionTitle')}"
            text = (item.get("noteText") or "").replace("\n", " / ")
            lines.append(f"- `{item.get('trainingLocalDay')}` {target}：**{text}**（`{item.get('noteKey')}`）")

    lines.extend(
        [
            "",
            f"## 3. 近期基线摘要（展示最近 {len(shown_ex)}/{len(all_ex)} 项，窗口起点 `{bases.get('windowCutoffDay') or '全量'}`）",
            "",
        ]
    )
    if not shown_ex:
        lines.append("当前筛选条件下无已完成工作组基线。")
    else:
        lines.append("| 日期 | 部位 | 动作（器械） | 最近完成组 | 侧别 | UUID |")
        lines.append("|---|---|---|---|---|---|")
        for b in shown_ex:
            equip = b.get("equipment") or "未记"
            sides = f"{'/'.join(b.get('latestWeightSides') or [])}/{'/'.join(b.get('latestRepsSides') or [])}"
            compact = (b.get("latestSetsCompact") or "").replace("|", "\\|")
            lines.append(
                f"| {b['latestTrainingDay']} | {b.get('muscleGroup') or '-'} | {b['exerciseName']}（{equip}） | {compact} | {sides} | `{b['exerciseID']}` |"
            )
    if len(all_ex) > len(shown_ex):
        lines.append(f"\n> 其余 {len(all_ex) - len(shown_ex)} 项已折叠，可加 `--muscle-group` 或 `--exercise-ids` 精确过滤。")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--store", type=Path, help="只读 SQLite 路径（default.store）")
    source.add_argument("--backup", type=Path, help="DataExportService 导出的完整 JSON 备份路径")
    source.add_argument("--latest-local-snapshot", action="store_true", help="自动选用本地最新手机只读快照")
    parser.add_argument("--constraints", type=Path, default=DEFAULT_CONSTRAINTS, help="当前生效约束 JSON 路径")
    parser.add_argument("--consumed-notes", type=Path, help="已消费备注清单路径")
    parser.add_argument("--since-days", type=int, default=DEFAULT_SINCE_DAYS, help="基线时间窗天数（默认 42）")
    parser.add_argument("--recent-days", type=int, default=DEFAULT_RECENT_DAYS, help="近期训练暴露天数（默认 7）")
    parser.add_argument("--include-out-of-window", action="store_true", help="包含超窗历史基线（默认仅窗内）")
    parser.add_argument("--muscle-group", nargs="*", help="按肌群关键词过滤基线（空格或逗号分隔）")
    parser.add_argument("--exercise-ids", nargs="*", help="按动作 UUID 过滤基线与备注（空格或逗号分隔）")
    parser.add_argument("--baseline-limit", type=int, default=DEFAULT_BASELINE_LIMIT, help="Markdown 最多展示基线条数（默认 24）")
    parser.add_argument("--cache-dir", type=Path, default=DEFAULT_CACHE_DIR, help="本地派生缓存目录")
    parser.add_argument("--no-cache", action="store_true", help="跳过本地缓存强制重算")
    parser.add_argument("--format", choices=("markdown", "json"), default="markdown", help="标准输出格式")
    parser.add_argument("--json-output", type=Path, help="另存完整 context-bundle.json 路径")
    args = parser.parse_args()

    if args.store:
        source_kind, source_path = "sqlite_store", args.store
    elif args.backup:
        source_kind, source_path = "backup_json", args.backup
    else:
        source_kind, source_path = "sqlite_store", _find_latest_local_snapshot_store()

    groups = []
    for raw in args.muscle_group or []:
        groups.extend(token.strip() for token in raw.split(",") if token.strip())
    ex_ids = []
    for raw in args.exercise_ids or []:
        ex_ids.extend(token.strip() for token in raw.split(",") if token.strip())

    bundle = build_coach_context(
        source_kind,
        source_path,
        constraints_path=args.constraints,
        consumed_notes_path=args.consumed_notes,
        since_days=args.since_days,
        recent_days=args.recent_days,
        within_window_only=not args.include_out_of_window,
        muscle_groups=groups or None,
        exercise_ids=ex_ids or None,
        baseline_limit=args.baseline_limit,
        cache_dir=args.cache_dir,
        use_cache=not args.no_cache,
    )

    if args.json_output:
        args.json_output.parent.mkdir(parents=True, exist_ok=True)
        args.json_output.write_text(json.dumps(bundle, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    if args.format == "json":
        print(json.dumps(bundle, ensure_ascii=False, indent=2))
    else:
        print(render_markdown(bundle), end="")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, FileNotFoundError, RuntimeError, OSError) as exc:
        raise SystemExit(str(exc))
