#!/usr/bin/env python3
"""Read-only plan-vs-actual workout review, progression candidate, and Deload signal analyzer.

Compares confirmed daily packet JSONs (or review.json) against completed App sessions from a
read-only SQLite store or backup JSON. Never modifies the phone, store, or plan files.
"""
import argparse
import datetime as dt
import importlib.util
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent


def _load_notes_module():
    spec = importlib.util.spec_from_file_location("xfit_notes_for_review", ROOT / "scripts/xfit-read-workout-notes.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


NOTES = _load_notes_module()


def load_planned_days(packet_paths=None, review_path=None):
    by_day = {}

    def ingest_packet(path_obj, payload):
        local_day = (payload.get("localDay") or "").strip()
        if not local_day:
            return
        confirmed_at = (payload.get("confirmedAt") or "").strip()
        entry = {
            "localDay": local_day,
            "title": (payload.get("title") or local_day).strip(),
            "confirmedAt": confirmed_at,
            "sourcePath": str(path_obj),
            "exercises": payload.get("exercises") or [],
        }
        prev = by_day.get(local_day)
        # Newer confirmedAt or later explicitly provided packet wins for the same day
        if prev is None or (confirmed_at >= prev["confirmedAt"]):
            by_day[local_day] = entry

    for raw in packet_paths or []:
        p = Path(raw)
        if p.is_dir():
            files = sorted(p.glob("*-packet.json"))
        else:
            files = [p]
        for f in files:
            payload = json.loads(f.read_text(encoding="utf-8"))
            if isinstance(payload, dict) and "localDay" in payload and "exercises" in payload:
                ingest_packet(f, payload)

    if review_path:
        rp = Path(review_path)
        payload = json.loads(rp.read_text(encoding="utf-8"))
        for session in payload.get("sessions", []):
            if not isinstance(session, dict):
                continue
            local_day = (session.get("localDay") or "").strip()
            if not local_day:
                continue
            ingest_packet(
                rp,
                {
                    "localDay": local_day,
                    "title": session.get("title") or session.get("key") or local_day,
                    "confirmedAt": "",
                    "exercises": session.get("exercises") or [],
                },
            )

    return [by_day[day] for day in sorted(by_day)]


def _format_planned_compact(planned_sets, volume_unit="kilogram"):
    if not planned_sets:
        return "无计划组"
    unit_suffix = {"meter": "m", "second": "s"}.get(volume_unit or "", "")
    parts = []
    for s in planned_sets:
        w = s.get("weight")
        p = s.get("prescription") or {}
        lo = p.get("repsLower", s.get("reps"))
        hi = p.get("repsUpper", s.get("reps"))
        rep_str = f"{lo}" if lo == hi else f"{lo}-{hi}"
        if volume_unit == "second" and (w is None or w == 0):
            parts.append(f"{rep_str}s")
        elif w is None or w == 0:
            parts.append(f"自重×{rep_str}")
        else:
            w_str = f"{int(w)}" if float(w).is_integer() else f"{w:g}"
            parts.append(f"{w_str}{unit_suffix}×{rep_str}")
    return " / ".join(parts)


def _evaluate_exercise_sets(planned_sets, actual_sets, planned_unit, actual_unit):
    if not actual_sets:
        return "NOT_COMPLETED", "无已完成工作组"
    if planned_unit and actual_unit and planned_unit != actual_unit:
        return "INCOMPARABLE", f"计量单位不同（计划={planned_unit}, 实际={actual_unit}）"

    n_plan = len(planned_sets)
    if len(actual_sets) < n_plan:
        return "BELOW_TARGET", f"完成 {len(actual_sets)}/{n_plan} 组"

    all_upper = True
    all_lower = True
    for p_set, a_set in zip(planned_sets, actual_sets[:n_plan]):
        p_w = p_set.get("weight")
        p_w_num = float(p_w) if p_w is not None else 0.0
        presc = p_set.get("prescription") or {}
        lo = presc.get("repsLower", p_set.get("reps") or 1)
        hi = presc.get("repsUpper", p_set.get("reps") or lo)
        a_w = a_set.get("weight")
        a_r = a_set.get("reps")

        weight_ok = (p_w_num <= 0) or (a_w is not None and float(a_w) >= p_w_num - 1e-6)
        if not weight_ok or a_r is None or a_r < lo:
            all_lower = False
            all_upper = False
            break
        if a_r < hi:
            all_upper = False

    extra_note = f"（另加 {len(actual_sets) - n_plan} 组）" if len(actual_sets) > n_plan else ""
    if all_upper:
        return "HIT_UPPER_BOUND", f"全部 {n_plan} 组达上限{extra_note}"
    if all_lower:
        return "ON_TARGET", f"全部 {n_plan} 组达目标区间{extra_note}"
    return "BELOW_TARGET", f"部分组未达目标重量或次数下限{extra_note}"


def _same_load_profile(sets_a, sets_b, n_compare):
    if len(sets_a) < n_compare or len(sets_b) < n_compare or n_compare == 0:
        return False
    for a, b in zip(sets_a[:n_compare], sets_b[:n_compare]):
        wa, wb = a.get("weight"), b.get("weight")
        if (wa is None) != (wb is None):
            return False
        if wa is not None and abs(float(wa) - float(wb)) > 1e-6:
            return False
    return True


def review_plan_vs_actual(dataset, planned_days, *, day_tolerance=1):
    completed_sessions = [s for s in dataset["sessions"] if s.get("status") == "completed"]
    se_by_session = {}
    for se in dataset["sessionExercises"]:
        se_by_session.setdefault(se.get("sessionID"), []).append(se)

    logs_by_se = {}
    for log in dataset["setLogs"]:
        logs_by_se.setdefault(log.get("sessionExerciseID"), []).append(log)

    # Pre-index all completed exercise histories for cross-session progression/regression signals
    history_by_ex = {}
    sessions_by_id = {s["id"]: s for s in completed_sessions if s.get("id")}
    for se in dataset["sessionExercises"]:
        sess = sessions_by_id.get(se.get("sessionID"))
        ex_id = se.get("exerciseID")
        if not sess or not ex_id:
            continue
        working, _ = NOTES.summarize_sets(logs_by_se.get(se["id"], []))
        if not working:
            continue
        history_by_ex.setdefault(ex_id, []).append(
            {
                "sessionID": sess["id"],
                "sessionExerciseID": se["id"],
                "trainingLocalDay": sess.get("trainingLocalDay") or "",
                "equipment": (se.get("equipment") or "").strip(),
                "volumeUnit": (se.get("volumeUnit") or "kilogram").strip(),
                "workingSets": working,
                "_sortKey": NOTES.session_sort_key(sess),
            }
        )
    for entries in history_by_ex.values():
        entries.sort(key=lambda item: item["_sortKey"])

    # Global maximum-overlap matching across planned days & completed sessions (prevents chronological stealing)
    candidate_pairs = []
    planned_id_sets = []
    for plan_idx, plan_day in enumerate(planned_days):
        p_date = dt.date.fromisoformat(plan_day["localDay"])
        planned_ids = {
            NOTES.normalize_uuid(e.get("catalogExerciseID"))
            for e in plan_day["exercises"]
            if NOTES.normalize_uuid(e.get("catalogExerciseID"))
        }
        planned_id_sets.append(planned_ids)
        if not planned_ids:
            continue
        for sess in completed_sessions:
            s_day_str = sess.get("trainingLocalDay") or ""
            if not s_day_str:
                continue
            delta = abs((dt.date.fromisoformat(s_day_str) - p_date).days)
            if delta > day_tolerance:
                continue
            actual_ids = {se.get("exerciseID") for se in se_by_session.get(sess["id"], []) if se.get("exerciseID")}
            overlap = len(planned_ids & actual_ids)
            if overlap == 0:
                continue
            overlap_ratio = overlap / max(1, len(planned_ids))
            title_bonus = 1 if (plan_day["title"] and plan_day["title"][:4] in (sess.get("templateName") or "")) else 0
            score = (overlap_ratio, overlap, title_bonus, -delta, sess.get("startedAtTs") or -1.0)
            candidate_pairs.append((score, plan_idx, sess))

    candidate_pairs.sort(key=lambda item: item[0], reverse=True)
    matched_session_by_plan = {}
    used_session_ids = set()
    for _, plan_idx, sess in candidate_pairs:
        if plan_idx in matched_session_by_plan or sess["id"] in used_session_ids:
            continue
        matched_session_by_plan[plan_idx] = sess
        used_session_ids.add(sess["id"])

    session_reports = []
    regressed_exercises = []
    progression_candidates = []

    for plan_idx, plan_day in enumerate(planned_days):
        best_session = matched_session_by_plan.get(plan_idx)

        if best_session is None:
            session_reports.append(
                {
                    "plannedDay": plan_day["localDay"],
                    "plannedTitle": plan_day["title"],
                    "matchStatus": "UNMATCHED",
                    "actualDay": None,
                    "actualSessionID": None,
                    "actualTitle": None,
                    "exercises": [
                        {
                            "catalogExerciseID": NOTES.normalize_uuid(e.get("catalogExerciseID")),
                            "displayName": e.get("displayName") or e.get("catalogName") or "unknown",
                            "plannedCompact": _format_planned_compact(e.get("plannedSets") or [], e.get("volumeUnit") or "kilogram"),
                            "actualCompact": "未匹配到已完成训练",
                            "verdict": "NOT_COMPLETED",
                            "verdictDetail": "对应日期窗口内无已完成记录",
                            "ownerNote": None,
                            "signals": [],
                        }
                        for e in plan_day["exercises"]
                    ],
                }
            )
            continue

        match_status = "EXACT_DAY" if best_session["trainingLocalDay"] == plan_day["localDay"] else "SHIFTED_DAY"
        actual_se_by_ex = {}
        for se in sorted(se_by_session.get(best_session["id"], []), key=lambda x: x.get("order", 0)):
            if se.get("exerciseID") and se["exerciseID"] not in actual_se_by_ex:
                actual_se_by_ex[se["exerciseID"]] = se

        ex_rows = []
        for p_ex in plan_day["exercises"]:
            ex_id = NOTES.normalize_uuid(p_ex.get("catalogExerciseID"))
            display_name = p_ex.get("displayName") or p_ex.get("catalogName") or "unknown"
            planned_sets = p_ex.get("plannedSets") or []
            planned_unit = (p_ex.get("volumeUnit") or "kilogram").strip()
            planned_compact = _format_planned_compact(planned_sets, planned_unit)

            actual_se = actual_se_by_ex.get(ex_id)
            if actual_se is None:
                ex_rows.append(
                    {
                        "catalogExerciseID": ex_id,
                        "displayName": display_name,
                        "plannedCompact": planned_compact,
                        "actualCompact": "当日未执行该动作",
                        "verdict": "NOT_COMPLETED",
                        "verdictDetail": "已完成场次中未包含此动作 UUID",
                        "ownerNote": None,
                        "signals": [],
                    }
                )
                continue

            actual_sets, _ = NOTES.summarize_sets(logs_by_se.get(actual_se["id"], []))
            actual_unit = (actual_se.get("volumeUnit") or "kilogram").strip()
            actual_compact = NOTES.format_sets_compact(actual_sets, actual_unit)
            verdict, detail = _evaluate_exercise_sets(planned_sets, actual_sets, planned_unit, actual_unit)

            origin, owner_text = NOTES.classify_note_origin(actual_se.get("performanceNotes") or "")
            owner_note = owner_text if origin == "owner" else None
            signals = []
            if owner_note:
                signals.append("OWNER_NOTE_PRIORITY")

            # Compare resistance lifts (kilogram/bodyweight) with immediately preceding comparable completed session
            is_strength_lift = actual_unit in ("kilogram", "bodyweight")
            hist = [
                h for h in history_by_ex.get(ex_id, [])
                if h["volumeUnit"] == actual_unit and h["sessionID"] != best_session["id"]
                and h["_sortKey"] < NOTES.session_sort_key(best_session)
            ] if is_strength_lift else []
            if hist and actual_sets:
                prev = hist[-1]
                n_cmp = min(len(planned_sets) or len(actual_sets), len(actual_sets), len(prev["workingSets"]))
                if _same_load_profile(actual_sets, prev["workingSets"], n_cmp):
                    cur_reps = sum(int(s.get("reps") or 0) for s in actual_sets[:n_cmp])
                    prev_reps = sum(int(s.get("reps") or 0) for s in prev["workingSets"][:n_cmp])
                    if verdict == "HIT_UPPER_BOUND":
                        prev_verdict, _ = _evaluate_exercise_sets(planned_sets[:n_cmp], prev["workingSets"][:n_cmp], planned_unit, prev["volumeUnit"])
                        if prev_verdict == "HIT_UPPER_BOUND":
                            signals.append("PROGRESSION_CANDIDATE")
                            progression_candidates.append(
                                {
                                    "exerciseID": ex_id,
                                    "displayName": display_name,
                                    "previousDay": prev["trainingLocalDay"],
                                    "currentDay": best_session["trainingLocalDay"],
                                }
                            )
                    if cur_reps < prev_reps and verdict != "HIT_UPPER_BOUND":
                        signals.append("REGRESSION_WARNING")
                        regressed_exercises.append(
                            {
                                "exerciseID": ex_id,
                                "displayName": display_name,
                                "previousDay": prev["trainingLocalDay"],
                                "currentDay": best_session["trainingLocalDay"],
                                "repDelta": cur_reps - prev_reps,
                            }
                        )

            ex_rows.append(
                {
                    "catalogExerciseID": ex_id,
                    "displayName": display_name,
                    "plannedCompact": planned_compact,
                    "actualCompact": actual_compact,
                    "verdict": verdict,
                    "verdictDetail": detail,
                    "feeling": actual_se.get("feeling"),
                    "ownerNote": owner_note,
                    "signals": signals,
                }
            )

        session_reports.append(
            {
                "plannedDay": plan_day["localDay"],
                "plannedTitle": plan_day["title"],
                "matchStatus": match_status,
                "actualDay": best_session["trainingLocalDay"],
                "actualSessionID": best_session["id"],
                "actualTitle": best_session.get("templateName") or "",
                "exercises": ex_rows,
            }
        )

    verdict_counts = {}
    for sr in session_reports:
        for row in sr["exercises"]:
            verdict_counts[row["verdict"]] = verdict_counts.get(row["verdict"], 0) + 1

    unique_regressed = {item["exerciseID"] for item in regressed_exercises if item.get("exerciseID")}
    deload_signal = {
        "triggered": len(unique_regressed) >= 2,
        "proposalOnly": True,
        "regressedExerciseCount": len(unique_regressed),
        "regressedExercises": regressed_exercises,
        "note": (
            "本期有 >=2 项动作在同负重下出现总次数下滑，建议复盘时结合恢复与周期周数评估是否安排 1 周保重减量 30%–40% 的 Deload 周（须本人确认）。"
            if len(unique_regressed) >= 2
            else "未触发同重多主项下滑 Deload 判据。"
        ),
    }

    return {
        "sourceKind": dataset["sourceKind"],
        "sourcePath": dataset["sourcePath"],
        "sessionCount": len(session_reports),
        "verdictCounts": verdict_counts,
        "progressionCandidates": progression_candidates,
        "deloadSignal": deload_signal,
        "sessions": session_reports,
    }


def render_markdown(report):
    lines = [
        "# X-Fit 计划 vs 实际自动复盘对照",
        "",
        f"- 来源：`{report['sourceKind']}`（`{report['sourcePath']}`）",
        f"- 判定汇总：{json.dumps(report['verdictCounts'], ensure_ascii=False)}",
        f"- 进阶候选：{len(report['progressionCandidates'])} 项｜Deload 提案信号：`{'触发（仅提案）' if report['deloadSignal']['triggered'] else '未触发'}`（{report['deloadSignal']['note']}）",
        "",
    ]
    for sr in report["sessions"]:
        shift = (
            f" → 实际 `{sr['actualDay']}` **{sr['actualTitle']}**（{sr['matchStatus']}）"
            if sr["actualDay"]
            else " → 未匹配到已完成场次"
        )
        lines.append(f"## {sr['plannedDay']} {sr['plannedTitle']}{shift}")
        lines.append("")
        lines.append("| 动作 | 原处方 | 实测完成 | 判定 | 本人备注 | 信号 |")
        lines.append("|---|---|---|---|---|---|")
        for row in sr["exercises"]:
            note = (row.get("ownerNote") or "-").replace("\n", " / ").replace("|", "\\|")
            sig = ", ".join(row.get("signals") or []) or "-"
            planned_cell = row["plannedCompact"].replace("|", "\\|")
            actual_cell = row["actualCompact"].replace("|", "\\|")
            lines.append(
                f"| {row['displayName']} | {planned_cell} | {actual_cell} | `{row['verdict']}` | {note} | {sig} |"
            )
        lines.append("")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--store", type=Path, help="只读 SQLite 路径（default.store）")
    source.add_argument("--backup", type=Path, help="DataExportService 导出的完整 JSON 备份路径")
    source.add_argument("--latest-local-snapshot", action="store_true", help="自动选用本地最新手机只读快照")
    parser.add_argument("--packets", nargs="*", type=Path, help="一个或多个确认 packet.json 文件或所在目录（后者覆盖同日旧版）")
    parser.add_argument("--review", type=Path, help="可选：直接对照 review.json")
    parser.add_argument("--day-tolerance", type=int, default=1, help="允许提前/顺延匹配的日历天容差（默认 1 天）")
    parser.add_argument("--format", choices=("markdown", "json"), default="markdown", help="标准输出格式")
    parser.add_argument("--json-output", type=Path, help="另存 JSON 复盘对照报告")
    args = parser.parse_args()

    if not args.packets and not args.review:
        raise SystemExit("请至少提供 --packets 或 --review")

    if args.store:
        dataset = NOTES.load_from_sqlite(args.store)
    elif args.backup:
        dataset = NOTES.load_from_backup_json(args.backup)
    else:
        dataset = NOTES.load_from_sqlite(NOTES.find_latest_local_snapshot_store())

    planned_days = load_planned_days(packet_paths=args.packets, review_path=args.review)
    if not planned_days:
        raise SystemExit("未加载到任何有效计划场次")

    report = review_plan_vs_actual(dataset, planned_days, day_tolerance=args.day_tolerance)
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
