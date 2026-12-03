#!/usr/bin/env python3
"""Read-only review of normal coach proposals against the project's confirmed personal constraints.

This validates structure and stated time assumptions, never acceptance, physiology or permission to import.
"""
import argparse
import datetime as dt
import json
import math
from pathlib import Path
import re
import sys

ROOT=Path(__file__).resolve().parent.parent
VALID_NOTE_DISPOSITIONS = {"applied", "deferred", "needs_clarification", "non_prescription"}
VALID_SESSION_TYPES = {"specialty", "composite"}
VALID_MOVEMENT_PATTERNS = {
    "horizontal_push",
    "vertical_push",
    "horizontal_pull",
    "vertical_pull",
    "compound",
    "isolation",
    "core_stability",
    "core_loaded",
    "technical",
}
COMPOUND_PATTERNS = {
    "horizontal_push",
    "vertical_push",
    "horizontal_pull",
    "vertical_pull",
    "compound",
}
PUSH_PATTERNS = {"horizontal_push", "vertical_push"}
PULL_PATTERNS = {"horizontal_pull", "vertical_pull"}
VALID_BLOCK_ROLES = {"main_block", "opening_core_stability", "core_consolidation", "antagonist_pair"}
VALID_STABILITY_DEMANDS = {"free_axial", "supported_compound", "isolation", "bodyweight_core"}
VALID_SHOULDER_HEADS = {"anterior", "lateral", "posterior"}
VALID_STAGES = {"full", "skeleton"}
DEFAULT_ARTWORK_CATALOG = ROOT / "FitnessApp/Resources/ExerciseArtworkCatalog.json"
LOAD_INC_RE = re.compile(r"(?:起始量|基准|下次|重量)?[^0-9\n]{0,6}(?:加|\+)\s*([0-9]+(?:\.[0-9]+)?)\s*(?:kg|公斤)?", re.IGNORECASE)
LOAD_DEC_RE = re.compile(r"(?:起始量|基准|下次|重量)?[^0-9\n]{0,6}(?:减|降|-)\s*([0-9]+(?:\.[0-9]+)?)\s*(?:kg|公斤)", re.IGNORECASE)


def is_finite_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def normalize_note_key(entry):
    if not isinstance(entry, dict):
        return None
    raw_key = entry.get('noteKey')
    if isinstance(raw_key, str) and raw_key.strip():
        return raw_key.strip().upper()
    se_id = entry.get('sourceSessionExerciseID') or entry.get('sessionExerciseID')
    if isinstance(se_id, str) and se_id.strip():
        token = se_id.strip().upper()
        return token if token.startswith('EXERCISE:') else 'EXERCISE:' + token
    session_id = entry.get('sourceSessionID') or entry.get('sessionID')
    if isinstance(session_id, str) and session_id.strip():
        token = session_id.strip().upper()
        return token if token.startswith('SESSION:') else 'SESSION:' + token
    return None


def _unwrap_notes_context(raw):
    if isinstance(raw, dict) and isinstance(raw.get("notesContext"), dict):
        return raw["notesContext"]
    return raw


def _unwrap_baselines_context(raw):
    if isinstance(raw, dict) and isinstance(raw.get("baselinesContext"), dict):
        return raw["baselinesContext"]
    return raw


def _parse_load_delta_intent(note_text):
    if not isinstance(note_text, str) or not note_text.strip():
        return None
    m_inc = LOAD_INC_RE.search(note_text)
    if m_inc:
        val = float(m_inc.group(1))
        if val > 0:
            return val
    m_dec = LOAD_DEC_RE.search(note_text)
    if m_dec:
        val = float(m_dec.group(1))
        if val > 0:
            return -val
    return None


def _is_valid_artwork_record(art):
    if not isinstance(art, dict):
        return False
    kind = art.get("kind")
    if kind == "namedImage":
        return isinstance(art.get("asset"), str) and bool(art["asset"].strip())
    if kind == "legacyTile":
        tile = art.get("tile")
        return isinstance(tile, int) and not isinstance(tile, bool) and tile >= 0
    return False


def validate_catalog(plan, catalog_data):
    issues = []
    if not isinstance(catalog_data, dict) or not isinstance(catalog_data.get("entries"), list) or not isinstance(catalog_data.get("artworks"), dict):
        return {"status": "FAIL", "checkedExercises": 0, "missingExerciseIDs": [], "missingArtworkIDs": []}, [
            "ExerciseArtworkCatalog.json 格式无效"
        ]
    entries_by_id = {}
    for entry in catalog_data["entries"]:
        if isinstance(entry, dict) and isinstance(entry.get("exerciseID"), str) and entry["exerciseID"].strip():
            entries_by_id[entry["exerciseID"].strip().upper()] = entry
    artworks = catalog_data["artworks"]

    checked = 0
    missing_ids = []
    missing_artworks = []
    for session in plan.get("sessions", []):
        if not isinstance(session, dict):
            continue
        key = session.get("key", "unknown")
        for e in session.get("exercises", []):
            if not isinstance(e, dict):
                continue
            ex_id_raw = e.get("catalogExerciseID")
            name = e.get("displayName", "unknown")
            if not isinstance(ex_id_raw, str) or not ex_id_raw.strip():
                continue
            checked += 1
            ex_id = ex_id_raw.strip().upper()
            entry = entries_by_id.get(ex_id)
            if entry is None:
                missing_ids.append(ex_id)
                issues.append(f"{key}：{name} 的 UUID（{ex_id}）未登记在动作配图目录，不能写入手机")
                continue
            art_id = entry.get("artworkID")
            art = artworks.get(art_id) if isinstance(art_id, str) else None
            if not _is_valid_artwork_record(art):
                missing_artworks.append(f"{ex_id}:{art_id}")
                issues.append(f"{key}：{name}（{ex_id}）缺少有效离线配图映射（artworkID={art_id}）")

    audit = {
        "status": "FAIL" if issues else "PASS",
        "checkedExercises": checked,
        "missingExerciseIDs": missing_ids,
        "missingArtworkIDs": missing_artworks,
    }
    return audit, issues


def validate_notes(plan, notes_context, baselines_context=None):
    notes_context = _unwrap_notes_context(notes_context)
    baselines_context = _unwrap_baselines_context(baselines_context)
    issues = []
    responses = plan.get('noteResponses')
    if responses is None:
        responses = []
    elif not isinstance(responses, list):
        return {'status': 'FAIL', 'requiredPendingCount': 0, 'addressedCount': 0, 'missingNoteKeys': []}, [
            'noteResponses 须为列表'
        ]

    known_notes = {}
    required_pending = {}
    planned_by_ex_id = {}
    for session in plan.get('sessions', []):
        if not isinstance(session, dict):
            continue
        for e in session.get('exercises', []):
            if isinstance(e, dict) and isinstance(e.get('catalogExerciseID'), str) and e['catalogExerciseID'].strip():
                ex_key = e['catalogExerciseID'].strip().upper()
                planned_by_ex_id.setdefault(ex_key, []).append(e)
    planned_exercise_ids = set(planned_by_ex_id)

    baseline_first_weight = {}
    if isinstance(baselines_context, dict):
        for item in baselines_context.get('exercises', []):
            if not isinstance(item, dict):
                continue
            ex_id = item.get('exerciseID')
            sets = item.get('latestWorkingSets') or []
            if isinstance(ex_id, str) and ex_id.strip() and sets and is_finite_number(sets[0].get('weight')):
                baseline_first_weight[ex_id.strip().upper()] = float(sets[0]['weight'])

    if notes_context is not None:
        if not isinstance(notes_context, dict) or not isinstance(notes_context.get('pendingNotes'), list):
            return {'status': 'FAIL', 'requiredPendingCount': 0, 'addressedCount': 0, 'missingNoteKeys': []}, [
                '备注上下文须包含 pendingNotes 列表'
            ]
        for bucket in ('pendingNotes', 'historicalOwnerNotes', 'consumedOwnerNotes', 'inProgressNotes'):
            for note in notes_context.get(bucket, []):
                if not isinstance(note, dict):
                    continue
                key = normalize_note_key(note)
                if key:
                    known_notes[key] = note
                ex_id = note.get('exerciseID')
                note_sets = note.get('completedWorkingSets') or []
                if (
                    isinstance(ex_id, str) and ex_id.strip()
                    and ex_id.strip().upper() not in baseline_first_weight
                    and note_sets and is_finite_number(note_sets[0].get('weight'))
                ):
                    baseline_first_weight[ex_id.strip().upper()] = float(note_sets[0]['weight'])
        for note in notes_context.get('pendingNotes', []):
            if not isinstance(note, dict):
                issues.append('备注上下文存在无效的待处理备注条目')
                continue
            key = normalize_note_key(note)
            if not key:
                issues.append('待处理备注缺少稳定 noteKey')
                continue
            scope = note.get('scope')
            ex_id = note.get('exerciseID')
            ex_key = ex_id.strip().upper() if isinstance(ex_id, str) and ex_id.strip() else None
            if scope == 'session' or (scope == 'exercise' and ex_key in planned_exercise_ids):
                required_pending[key] = note

    seen_keys = set()
    valid_response_keys = set()
    load_checks = 0
    for index, item in enumerate(responses, 1):
        prefix = f'备注回应{index}：'
        if not isinstance(item, dict):
            issues.append(prefix + '须为对象')
            continue
        key = normalize_note_key(item)
        if not key:
            issues.append(prefix + '缺少 noteKey 或来源 ID（sourceSessionExerciseID/sourceSessionID）')
            continue
        if key in seen_keys:
            issues.append(prefix + f'重复响应同一备注 {key}')
            continue
        seen_keys.add(key)

        disposition = item.get('disposition')
        if disposition not in VALID_NOTE_DISPOSITIONS:
            issues.append(prefix + f'disposition 无效，须为 {sorted(VALID_NOTE_DISPOSITIONS)} 之一')
            continue

        original = item.get('originalNote')
        summary = item.get('actionSummary')
        if not isinstance(original, str) or not original.strip():
            issues.append(prefix + '缺少备注原文 originalNote')
            continue
        if not isinstance(summary, str) or not summary.strip():
            issues.append(prefix + '缺少处置说明 actionSummary')
            continue

        if key in known_notes:
            expected_text = (known_notes[key].get('noteText') or '').strip()
            if expected_text and original.strip() != expected_text:
                issues.append(prefix + f'备注原文与真实记录不一致（{key}）')
                continue

        # Verify load delta realization when disposition == applied and baseline weight is available
        if disposition == 'applied' and key in known_notes:
            note_meta = known_notes[key]
            ex_id = note_meta.get('exerciseID')
            ex_key = ex_id.strip().upper() if isinstance(ex_id, str) and ex_id.strip() else None
            delta = _parse_load_delta_intent(original)
            override_reason = item.get('overrideReason')
            has_override = isinstance(override_reason, str) and bool(override_reason.strip())
            if delta is not None and ex_key in planned_by_ex_id and ex_key in baseline_first_weight and not has_override:
                base_w = baseline_first_weight[ex_key]
                for planned_ex in planned_by_ex_id[ex_key]:
                    p_sets = planned_ex.get('plannedSets') or []
                    if p_sets and is_finite_number(p_sets[0].get('weight')):
                        load_checks += 1
                        planned_w = float(p_sets[0]['weight'])
                        if delta > 0 and planned_w <= base_w:
                            issues.append(
                                prefix + f'备注 {key} 声明已采纳加量（+{delta:g}），但处方首组重量（{planned_w:g}）未高于基线（{base_w:g}）且未写明 overrideReason'
                            )
                        elif delta < 0 and planned_w >= base_w:
                            issues.append(
                                prefix + f'备注 {key} 声明已采纳减量（{delta:g}），但处方首组重量（{planned_w:g}）未低于基线（{base_w:g}）且未写明 overrideReason'
                            )

        valid_response_keys.add(key)

    missing_keys = []
    for key, note in required_pending.items():
        if key not in valid_response_keys:
            missing_keys.append(note.get('noteKey') or key)
            label = note.get('exerciseName') or note.get('sessionTitle') or key
            issues.append(f'未响应待处理备注：{note.get("trainingLocalDay", "未知日期")} {label}（{note.get("noteKey") or key}）')

    addressed_required = len(required_pending) - len(missing_keys)
    audit = {
        'status': 'FAIL' if issues else 'PASS',
        'requiredPendingCount': len(required_pending),
        'addressedCount': addressed_required,
        'totalResponses': len(valid_response_keys),
        'missingNoteKeys': missing_keys,
    }
    if load_checks > 0:
        audit['loadDeltaChecks'] = load_checks
    return audit, issues


def execution_block_adjustments(blocks, exercises, standalone_seconds):
    issues = []
    timings = []
    adjustment = 0
    if not isinstance(blocks, list):
        return 0, [], ['交替执行块须为列表']
    by_id = {e.get('catalogExerciseID'): e for e in exercises}
    used = set()
    for number, block in enumerate(blocks, 1):
        prefix = f'交替执行块{number}：'
        if not isinstance(block, dict):
            issues.append(prefix + '缺少动作及逐组时间线')
            continue
        ids = block.get('exerciseIDs')
        if not isinstance(ids, list) or len(ids) != 2 or not all(isinstance(i, str) and i for i in ids) or len(set(ids)) != 2:
            issues.append(prefix + '须绑定两个不同的准确动作身份')
            continue
        if any(i not in by_id or i not in standalone_seconds or by_id[i]['category'] not in ('resistance', 'core') for i in ids):
            issues.append(prefix + '只能引用本课有完整估时的抗阻或核心动作')
            continue
        if used.intersection(ids):
            issues.append(prefix + '动作不能跨交替块重复使用')
            continue
        used.update(ids)
        events = block.get('events')
        if not isinstance(events, list) or not events:
            issues.append(prefix + '缺少逐组执行事件')
            continue
        expected = {(i, index) for i in ids for index in range(len(by_id[i].get('plannedSets', [])))}
        seen = set()
        spans = []
        block_issues = []
        for event in events:
            if not isinstance(event, dict):
                block_issues.append('执行事件须包含动作、组序号和开始秒数')
                continue
            exercise_id, index, start = (event.get(k) for k in ('exerciseID', 'setIndex', 'startSeconds'))
            if not isinstance(exercise_id, str) or type(index) is not int or (exercise_id, index) not in expected:
                block_issues.append('执行事件引用了未知动作或无效组序号')
                continue
            if type(start) not in (int, float) or not math.isfinite(start) or start < 0:
                block_issues.append('开始秒数须为有限非负数')
                continue
            if (exercise_id, index) in seen:
                block_issues.append('同一工作组不能重复执行')
                continue
            seen.add((exercise_id, index))
            duration = by_id[exercise_id]['timeEstimate']['setSeconds']
            spans.append((start, start + duration, exercise_id, index))
        if seen != expected:
            block_issues.append('须将两个动作的全部工作组各覆盖一次')
        spans.sort()
        if any(current[0] < previous[1] for previous, current in zip(spans, spans[1:])):
            block_issues.append('工作组执行时间不能重叠')
        rests = {}
        for exercise_id in ids:
            own = [span for span in spans if span[2] == exercise_id]
            if [span[3] for span in own] != list(range(len(by_id[exercise_id]['plannedSets']))):
                block_issues.append('同一动作须按原逐组顺序执行')
            rests[exercise_id] = []
            for previous, current in zip(own, own[1:]):
                rest = current[0] - previous[1]
                target = by_id[exercise_id]['plannedSets'][previous[3]].get('prescription', {})
                lower, upper = target.get('restLowerSeconds'), target.get('restUpperSeconds')
                if not all(type(v) in (int, float) and math.isfinite(v) for v in (lower, upper)) or not lower <= rest <= upper:
                    block_issues.append('同一动作的实际组间休息须落在该组原定范围内')
                rests[exercise_id].append(rest)
        if block_issues:
            issues.extend(prefix + issue for issue in dict.fromkeys(block_issues))
            continue
        preparation = sum(by_id[i]['timeEstimate']['warmupSeconds'] + by_id[i]['timeEstimate']['transitionSeconds'] for i in ids)
        duration = max(span[1] for span in spans) + preparation
        standalone = sum(standalone_seconds[i] for i in ids)
        adjustment += duration - standalone
        timings.append({'exerciseIDs': ids, 'estimatedSeconds': duration, 'standaloneSeconds': standalone,
                        'preparationSeconds': preparation, 'restsByExercise': rests})
    return adjustment, timings, issues


def session_has_sequence_fields(session, formal):
    if any(k in session for k in ("sessionType", "primaryMuscleGroups")):
        return True
    return any(
        any(k in e for k in ("muscleGroup", "movementPattern", "blockRole", "stabilityDemand", "subPattern", "isChestFly"))
        for e in formal
    )


def plan_has_week_fields(plan):
    if any(k in plan for k in ("weekConstraints", "cardioDays")):
        return True
    for session in plan.get("sessions", []):
        if not isinstance(session, dict):
            continue
        if any(k in session for k in ("localDay", "loadTags")):
            return True
        for e in session.get("exercises", []):
            if isinstance(e, dict) and any(k in e for k in ("shoulderHead", "loadTags")):
                return True
    return False


def _parse_iso_day(value):
    if not isinstance(value, str) or not value.strip():
        return None
    try:
        return dt.date.fromisoformat(value.strip())
    except ValueError:
        return None


def validate_sequence(session, formal):
    issues = []
    session_type = session.get("sessionType")
    if session_type not in VALID_SESSION_TYPES:
        issues.append(f"课型 sessionType 须为 {sorted(VALID_SESSION_TYPES)} 之一")

    meta = []
    schema_incomplete = False
    for e in formal:
        name = e.get("displayName", "unknown")
        mg_raw = e.get("muscleGroup")
        mp_raw = e.get("movementPattern")
        role_raw = e.get("blockRole", "main_block")
        stab_raw = e.get("stabilityDemand")
        sub_raw = e.get("subPattern")
        mg = mg_raw.strip().lower() if isinstance(mg_raw, str) and mg_raw.strip() else None
        mp = mp_raw.strip().lower() if isinstance(mp_raw, str) and mp_raw.strip() else None
        role = role_raw.strip().lower() if isinstance(role_raw, str) and role_raw.strip() else None
        stab = stab_raw.strip().lower() if isinstance(stab_raw, str) and stab_raw.strip() else None
        sub = sub_raw.strip().lower() if isinstance(sub_raw, str) and sub_raw.strip() else None
        if not mg:
            issues.append(name + "缺少有效 muscleGroup")
            schema_incomplete = True
        if mp not in VALID_MOVEMENT_PATTERNS:
            issues.append(name + f"缺少有效 movementPattern（须为 {sorted(VALID_MOVEMENT_PATTERNS)} 之一）")
            schema_incomplete = True
        if role not in VALID_BLOCK_ROLES:
            issues.append(name + f"的 blockRole 无效（须为 {sorted(VALID_BLOCK_ROLES)} 之一）")
            schema_incomplete = True
        if stab_raw is not None and stab not in VALID_STABILITY_DEMANDS:
            issues.append(name + f"的 stabilityDemand 无效（须为 {sorted(VALID_STABILITY_DEMANDS)} 之一）")
            schema_incomplete = True
        meta.append({
            "name": name,
            "id": e.get("catalogExerciseID"),
            "mg": mg,
            "mp": mp,
            "role": role,
            "stab": stab,
            "isChestFly": e.get("isChestFly") is True or sub == "chest_fly",
            "primaryTarget": e.get("primaryTarget") is True,
        })

    if schema_incomplete:
        return {
            "status": "FAIL",
            "sessionType": session_type,
            "moduleFlow": [],
            "countsByMuscleGroup": {},
        }, issues

    # 1. Opening core stability placement check
    first_non_opening = next(
        (idx for idx, item in enumerate(meta) if item["role"] != "opening_core_stability"),
        len(meta),
    )
    for idx, item in enumerate(meta):
        if item["role"] == "opening_core_stability":
            if item["mg"] != "core" or item["mp"] != "core_stability":
                issues.append(item["name"] + "标记为 opening_core_stability 时须满足 muscleGroup=core 且 movementPattern=core_stability")
            if idx > first_non_opening:
                issues.append(item["name"] + "作为 opening_core_stability 须排在首个主力抗阻动作之前")

    # 2. Muscle-block contiguity (excluding opening_core_stability)
    seen_closed = set()
    prev_mg = None
    module_flow = []
    split_groups = []
    for item in meta:
        if item["role"] == "opening_core_stability":
            module_flow.append("opening_core_stability")
            continue
        mg = item["mg"]
        if mg != prev_mg:
            if prev_mg is not None:
                seen_closed.add(prev_mg)
            if mg in seen_closed and mg not in split_groups:
                split_groups.append(mg)
                issues.append(f"同部位动作被拆散：{mg} 出现在非连续片段，须成块连续完成")
            module_flow.append(mg)
            prev_mg = mg

    # 3. Push-chain collision & pull-buffer check
    v_push = [i for i, m in enumerate(meta) if m["mp"] == "vertical_push"]
    h_push = [i for i, m in enumerate(meta) if m["mp"] == "horizontal_push"]
    pulls = [i for i, m in enumerate(meta) if m["mp"] in PULL_PATTERNS]
    if any(vp < hp and not any(vp < p < hp for p in pulls) for vp in v_push for hp in h_push):
        issues.append("垂直推（如肩推）不能在缺少拉类拮抗缓冲时排在水平推（如卧推）之前")
    if pulls and any(hp < vp and not any(hp < p < vp for p in pulls) for hp in h_push for vp in v_push):
        issues.append("同课含拉类动作时，水平推与垂直推之间须安排拉类动作拮抗缓冲")

    # 4. Synergist & intra-muscle isolation-before-compound & loaded-core-before-compound checks
    if any(
        m["mg"] == "triceps" and m["mp"] == "isolation" and any(meta[j]["mp"] in PUSH_PATTERNS for j in range(i + 1, len(meta)))
        for i, m in enumerate(meta)
    ):
        issues.append("三头孤立动作不能排在推举类复合主项之前")
    if any(
        m["mg"] == "biceps" and m["mp"] == "isolation" and any(meta[j]["mp"] in PULL_PATTERNS for j in range(i + 1, len(meta)))
        for i, m in enumerate(meta)
    ):
        issues.append("二头孤立动作不能排在拉类复合主项之前")
    reported_iso = set()
    for i, m in enumerate(meta):
        if m["mp"] == "isolation" and m["mg"] not in reported_iso:
            if any(meta[j]["mg"] == m["mg"] and meta[j]["mp"] in COMPOUND_PATTERNS for j in range(i + 1, len(meta))):
                reported_iso.add(m["mg"])
                issues.append(f"同部位 {m['mg']} 的单关节孤立动作不应排在复合主项之前")
    first_compound_idx = next((i for i, m in enumerate(meta) if m["mp"] in COMPOUND_PATTERNS), None)
    if first_compound_idx is not None and any(
        meta[i]["mp"] == "core_loaded" for i in range(first_compound_idx)
    ):
        issues.append("高负荷负重核心不应排在首个复合主项之前（开场穿插仅用稳定型核心）")

    # 4b. Free-weight axial stability gradient (free_axial before same-muscle same-pattern supported_compound)
    for i, m in enumerate(meta):
        if m["stab"] == "free_axial" and m["mp"] in COMPOUND_PATTERNS:
            if any(
                meta[j]["mg"] == m["mg"] and meta[j]["mp"] == m["mp"] and meta[j]["stab"] == "supported_compound"
                for j in range(i)
            ):
                issues.append(f"同部位同方向自由重量轴向主项（{m['name']}）应排在固定/支撑器械复合动作之前")

    # 4c. Chest fly cap (at most 1 per session)
    chest_fly_count = sum(1 for m in meta if m["isChestFly"])
    if chest_fly_count > 1:
        issues.append(f"单课胸部夹胸类动作至多安排 1 个（当前 {chest_fly_count} 个）")

    # 5. Alternating block adjacency check
    id_to_idx = {m["id"]: idx for idx, m in enumerate(meta) if m["id"]}
    for number, block in enumerate(session.get("executionBlocks", []), 1):
        if not isinstance(block, dict):
            continue
        ids = block.get("exerciseIDs")
        if isinstance(ids, list) and len(ids) == 2 and all(i in id_to_idx for i in ids):
            if abs(id_to_idx[ids[0]] - id_to_idx[ids[1]]) != 1:
                issues.append(f"交替执行块{number}：两个动作在菜单中须直接相邻，不得跨动作穿插")

    # 6. Minimum exercises per muscle group & composite primary compound requirement
    counts_by_mg = {}
    for m in meta:
        counts_by_mg[m["mg"]] = counts_by_mg.get(m["mg"], 0) + 1

    if session_type in VALID_SESSION_TYPES:
        label = "专项课" if session_type == "specialty" else "综合课"
        for mg, count in counts_by_mg.items():
            if count < 2:
                issues.append(f"{label}部位 {mg} 仅安排 {count} 个动作，低于最少 2 个动作下限")

    if session_type == "composite":
        declared = session.get("primaryMuscleGroups")
        if declared is not None:
            if not isinstance(declared, list) or not declared or not all(isinstance(g, str) and g.strip() for g in declared):
                issues.append("综合课 primaryMuscleGroups 须为非空肌群名称列表")
                primary_groups = []
            else:
                primary_groups = list(dict.fromkeys(g.strip().lower() for g in declared))
        else:
            primary_groups = list(dict.fromkeys(m["mg"] for m in meta if m["primaryTarget"]))
            if not primary_groups:
                issues.append("综合课须声明主力肌群（primaryMuscleGroups 或 primaryTarget）")

        for pg in primary_groups:
            if counts_by_mg.get(pg, 0) == 0:
                issues.append(f"综合课主力肌群 {pg} 未安排动作（须至少 2 个动作且含复合动作）")
                continue
            if not any(m["mg"] == pg and m["mp"] in COMPOUND_PATTERNS for m in meta):
                issues.append(f"综合课主力肌群 {pg} 缺少复合型动作")

    audit = {
        "status": "FAIL" if issues else "PASS",
        "sessionType": session_type,
        "moduleFlow": module_flow,
        "countsByMuscleGroup": counts_by_mg,
    }
    return audit, issues


def validate_week(plan, require_week=False, default_set_count=0):
    issues = []
    week_cfg = plan.get("weekConstraints")
    if week_cfg is None:
        week_cfg = {}
    elif not isinstance(week_cfg, dict):
        return {"status": "FAIL"}, ["weekConstraints 须为对象"]

    sessions = [s for s in plan.get("sessions", []) if isinstance(s, dict)]
    cardio_days = plan.get("cardioDays", [])
    if cardio_days is None:
        cardio_days = []
    elif not isinstance(cardio_days, list):
        issues.append("cardioDays 须为列表")
        cardio_days = []

    no_repeat_raw = week_cfg.get("noRepeatMuscleGroups")
    if no_repeat_raw is None:
        no_repeat_groups = ["shoulders"] if week_cfg.get("weekType") == "upper" else []
    elif isinstance(no_repeat_raw, list) and all(isinstance(g, str) and g.strip() for g in no_repeat_raw):
        no_repeat_groups = list(dict.fromkeys(g.strip().lower() for g in no_repeat_raw))
    else:
        issues.append("weekConstraints.noRepeatMuscleGroups 须为肌群名称列表")
        no_repeat_groups = []

    seen_by_group = {g: {} for g in no_repeat_groups}
    distinct_core_ids = set()
    shoulder_sets_by_head = {"anterior": 0, "lateral": 0, "posterior": 0}
    weekly_sets_by_pattern = {"push": 0, "pull": 0, "core": 0, "other": 0}
    spinal_axial_days = []
    calf_impact_days = []
    jump_rope_days = []

    for session in sessions:
        key = session.get("key", "unknown")
        day_raw = session.get("localDay")
        day = _parse_iso_day(day_raw)
        if day_raw is not None and day is None:
            issues.append(f"{key}：localDay 日期格式无效（须为 YYYY-MM-DD）")
        elif require_week and len(sessions) > 1 and day is None:
            issues.append(f"{key}：整周校验缺少有效 localDay（YYYY-MM-DD）")

        s_tags = {
            t.strip().lower()
            for t in (session.get("loadTags") or [])
            if isinstance(t, str) and t.strip()
        }
        has_spinal_axial = "spinal_axial" in s_tags
        has_calf_impact = "calf_impact" in s_tags
        has_jump_rope = "jump_rope" in s_tags

        for e in session.get("exercises", []):
            if not isinstance(e, dict):
                continue
            mg_raw = e.get("muscleGroup")
            mp_raw = e.get("movementPattern")
            stab_raw = e.get("stabilityDemand")
            head_raw = e.get("shoulderHead")
            ex_id = e.get("catalogExerciseID")
            ex_name = e.get("displayName", "unknown")
            planned_sets = e.get("plannedSets")
            if isinstance(planned_sets, list) and planned_sets:
                set_count = len(planned_sets)
            elif isinstance(e.get("plannedSetCount"), int) and not isinstance(e.get("plannedSetCount"), bool):
                set_count = e["plannedSetCount"]
            else:
                set_count = default_set_count

            mg = mg_raw.strip().lower() if isinstance(mg_raw, str) and mg_raw.strip() else ""
            mp = mp_raw.strip().lower() if isinstance(mp_raw, str) and mp_raw.strip() else ""
            stab = stab_raw.strip().lower() if isinstance(stab_raw, str) and stab_raw.strip() else ""
            e_tags = {
                t.strip().lower()
                for t in (e.get("loadTags") or [])
                if isinstance(t, str) and t.strip()
            }

            if stab == "free_axial" or "spinal_axial" in e_tags:
                has_spinal_axial = True
            if "calf_impact" in e_tags:
                has_calf_impact = True
            if "jump_rope" in e_tags:
                has_jump_rope = True

            if mg == "core" and ex_id:
                distinct_core_ids.add(ex_id)

            if mg in seen_by_group and ex_id:
                seen_by_group[mg].setdefault(ex_id, []).append((key, ex_name))

            if head_raw is not None:
                head = head_raw.strip().lower() if isinstance(head_raw, str) else ""
                if head not in VALID_SHOULDER_HEADS:
                    issues.append(f"{key}：{ex_name}的 shoulderHead 无效（须为 {sorted(VALID_SHOULDER_HEADS)} 之一）")
                else:
                    shoulder_sets_by_head[head] += set_count

            if mp in PUSH_PATTERNS or (mp == "isolation" and mg in ("chest", "triceps")) or (
                mg == "shoulders" and head_raw in ("anterior", "lateral")
            ):
                weekly_sets_by_pattern["push"] += set_count
            elif mp in PULL_PATTERNS or (mp == "isolation" and mg in ("back", "biceps")) or (
                mg == "shoulders" and head_raw == "posterior"
            ):
                weekly_sets_by_pattern["pull"] += set_count
            elif mg == "core" or mp in ("core_stability", "core_loaded"):
                weekly_sets_by_pattern["core"] += set_count
            else:
                weekly_sets_by_pattern["other"] += set_count

        if day is not None:
            if has_spinal_axial:
                spinal_axial_days.append((day, key))
            if has_calf_impact:
                calf_impact_days.append((day, key))
            if has_jump_rope:
                jump_rope_days.append((day, key))

    for item in cardio_days:
        if not isinstance(item, dict):
            issues.append("cardioDays 条目须为对象")
            continue
        c_day = _parse_iso_day(item.get("localDay"))
        if c_day is None:
            issues.append("cardioDays 条目缺少有效 localDay（YYYY-MM-DD）")
            continue
        act = (item.get("activity") or "").strip().lower() if isinstance(item.get("activity"), str) else ""
        c_tags = {t.strip().lower() for t in (item.get("loadTags") or []) if isinstance(t, str) and t.strip()}
        if act == "jump_rope" or "jump_rope" in c_tags:
            jump_rope_days.append((c_day, act or "jump_rope"))

    # 1. Cross-day zero-repeat check
    repeated = []
    for mg, id_map in seen_by_group.items():
        for ex_id, occurrences in id_map.items():
            if len(occurrences) > 1:
                keys_text = "、".join(occ[0] for occ in occurrences)
                ex_name = occurrences[0][1]
                repeated.append({"muscleGroup": mg, "exerciseID": ex_id, "exerciseName": ex_name, "sessions": [o[0] for o in occurrences]})
                issues.append(f"整周 {mg} 动作跨日重复：{ex_name}（{ex_id}）出现在 {keys_text}")

    # 2. Weekly distinct core exercises floor
    check_core = require_week or ("minDistinctCoreExercises" in week_cfg) or len(sessions) >= 3
    min_core = week_cfg.get("minDistinctCoreExercises", 4)
    core_exception = week_cfg.get("coreExceptionReason")
    has_core_exception = isinstance(core_exception, str) and bool(core_exception.strip())
    if check_core and not has_core_exception:
        if not isinstance(min_core, int) or isinstance(min_core, bool) or min_core < 0:
            issues.append("weekConstraints.minDistinctCoreExercises 须为非负整数")
        elif len(distinct_core_ids) < min_core:
            issues.append(f"整周不同腹部动作仅 {len(distinct_core_ids)} 个，低于最少 {min_core} 个下限且未声明腹部例外原因")

    # 3. Cross-day hidden fatigue spacing
    min_axial_gap = week_cfg.get("minCalendarDaysBetweenSpinalAxialSessions", 2)
    spinal_axial_days.sort()
    for (d1, k1), (d2, k2) in zip(spinal_axial_days, spinal_axial_days[1:]):
        if (d2 - d1).days < min_axial_gap:
            issues.append(f"跨日隐形负荷冲突：脊柱轴向负重课 {d1.isoformat()}（{k1}）与 {d2.isoformat()}（{k2}）间隔不足 {min_axial_gap} 天")

    min_calf_jump_gap = week_cfg.get("minCalendarDaysBetweenCalfImpactAndJumpRope", 2)
    reported_cj = set()
    for d_calf, k_calf in calf_impact_days:
        for d_jump, k_jump in jump_rope_days:
            if abs((d_calf - d_jump).days) < min_calf_jump_gap:
                pair = (d_calf.isoformat(), d_jump.isoformat())
                if pair not in reported_cj:
                    reported_cj.add(pair)
                    issues.append(
                        f"跨日隐形负荷冲突：提踵负荷 {d_calf.isoformat()}（{k_calf}）与跳绳 {d_jump.isoformat()}（{k_jump}）间隔不足 {min_calf_jump_gap} 天"
                    )

    # 4. Weekly shoulder head balance check
    min_head_sets = week_cfg.get("minShoulderSetsPerHead")
    if min_head_sets is not None:
        if not isinstance(min_head_sets, int) or isinstance(min_head_sets, bool) or min_head_sets < 0:
            issues.append("weekConstraints.minShoulderSetsPerHead 须为非负整数")
        else:
            for head in ("anterior", "lateral", "posterior"):
                if shoulder_sets_by_head[head] < min_head_sets:
                    issues.append(f"整周肩部 {head} 束直接工作组仅 {shoulder_sets_by_head[head]} 组，低于 {min_head_sets} 组平衡下限")

    push_sets = weekly_sets_by_pattern["push"]
    pull_sets = weekly_sets_by_pattern["pull"]
    audit = {
        "status": "FAIL" if issues else "PASS",
        "sessionCount": len(sessions),
        "distinctCoreExercises": len(distinct_core_ids),
        "repeatedExercises": repeated,
        "shoulderSetsByHead": shoulder_sets_by_head,
        "weeklySetsByMovementGroup": weekly_sets_by_pattern,
        "pushToPullRatio": round(push_sets / pull_sets, 2) if pull_sets > 0 else None,
        "spinalAxialDays": [d.isoformat() for d, _ in spinal_axial_days],
        "calfImpactDays": [d.isoformat() for d, _ in calf_impact_days],
        "jumpRopeDays": [d.isoformat() for d, _ in jump_rope_days],
    }
    return audit, issues


def validate(
    plan,
    preferences,
    notes_context=None,
    require_sequence=False,
    require_week=False,
    stage='full',
    catalog_data=None,
    baselines_context=None,
):
    if stage not in VALID_STAGES:
        raise ValueError(f"stage 须为 {sorted(VALID_STAGES)} 之一")
    is_skeleton = stage == 'skeleton'
    errors=[];sessions=[]
    if plan.get('preferenceVersion')!=preferences['version']:
        errors.append('候选未绑定当前整课偏好版本')
    if not plan.get('sessions'):
        errors.append('缺少候选场次')
    for session in plan.get('sessions',[]):
        key=session.get('key','unknown');items=session.get('exercises',[])
        issues=[]
        formal=[e for e in items if e.get('category') in ('resistance','core','technical')]
        if len(formal)!=len(items): issues.append('正式菜单混入热身/未知分类，不能凑动作数')
        if not preferences['formalExercisesMin']<=len(formal)<=preferences['formalExercisesMax']:
            issues.append(f"正式动作{len(formal)}，应为{preferences['formalExercisesMin']}—{preferences['formalExercisesMax']}")
        ids=[e.get('catalogExerciseID') for e in formal]
        if not all(ids):issues.append('存在尚未登记/绑定的精确动作身份，不能生成手机导入包')
        known_ids=[i for i in ids if i]
        if len(known_ids)!=len(set(known_ids)):issues.append('重复动作凑数')
        primary=[e for e in formal if e.get('category')=='resistance' and e.get('primaryTarget') is True]
        if len(primary)<preferences['primaryResistanceExercisesMin']:issues.append('目标主肌群抗阻动作不足')
        roles={e.get('loadRole') for e in formal if e.get('category')=='resistance'}
        if not is_skeleton or any(e.get('loadRole') is not None for e in formal if e.get('category')=='resistance'):
            if not set(preferences['requiredResistanceLoadRoles'])<=roles:issues.append('常规抗阻缺少重/中/轻任务')

        if is_skeleton:
            sequence_audit, sequence_issues = validate_sequence(session, formal)
            issues.extend(sequence_issues)
            result = {
                'key': key,
                'stage': 'skeleton',
                'formalExercises': len(formal),
                'primaryExercises': len(primary),
                'status': 'FAIL' if issues else 'PASS_SKELETON_ONLY',
                'issues': issues,
                'sequenceAudit': sequence_audit,
            }
            sessions.append(result)
            errors.extend(key+'：'+s for s in issues)
            continue

        overhead=session.get('generalWarmupSeconds');buffer=session.get('bufferSeconds')
        if not is_finite_number(overhead) or overhead<0 or not is_finite_number(buffer) or buffer<=0:
            issues.append('缺少一般热身或正数缓冲预算');overhead=0;buffer=0
        seconds=overhead+buffer;counts={'resistance':0,'core':0,'technical':0};timings=[];standalone_seconds={}
        for e in formal:
            name=e.get('displayName','unknown');sets=e.get('plannedSets',[])
            minimum=preferences['prioritySetsMin'] if e.get('priority') else preferences['regularSetsMin']
            if e['category']!='technical' and len(sets)<minimum:issues.append(name+'工作组不足')
            if not sets:issues.append(name+'没有逐组计划')
            if not e.get('task') or not e.get('evidenceNote') or not e.get('loadGuidance'):issues.append(name+'缺少任务/负重依据/计量说明')
            timing=e.get('timeEstimate',{});required=('setSeconds','warmupSeconds','transitionSeconds')
            if not all(is_finite_number(timing.get(k)) and timing[k]>=0 for k in required) or timing.get('setSeconds',0)<=0:
                issues.append(name+'缺少完整执行/热身/换器械估时');continue
            if any(s.get('repsSide')=='single' for s in sets) and timing.get('includesBothSides') is not True:
                issues.append(name+'单侧估时未包含双侧与换侧')
            pauses=[]
            for s in sets:
                p=s.get('prescription',{})
                if not all(k in p for k in ('repsLower','repsUpper','restLowerSeconds','restUpperSeconds')):
                    issues.append(name+'缺少逐组范围或休息');continue
                if not all(is_finite_number(p[k]) for k in ('repsLower','repsUpper','restLowerSeconds','restUpperSeconds')) or not 1<=p['repsLower']<=p['repsUpper'] or not 0<=p['restLowerSeconds']<=p['restUpperSeconds']:
                    issues.append(name+'逐组目标无效');continue
                if e.get('volumeUnit')=='second' and timing['setSeconds']<p['repsUpper']:
                    issues.append(name+'计时组执行估时短于目标')
                pauses.append(p['restUpperSeconds'])
            duration=len(sets)*timing['setSeconds']+sum(pauses[:-1])+timing['warmupSeconds']+timing['transitionSeconds']
            seconds+=duration;counts[e['category']]+=len(sets)
            timings.append({'exercise':name,'estimatedSeconds':duration})
            standalone_seconds[e.get('catalogExerciseID')]=duration
        adjustment, block_timings, block_issues = execution_block_adjustments(session.get('executionBlocks', []), formal, standalone_seconds)
        seconds += adjustment
        issues.extend(block_issues)
        sequence_audit = None
        if require_sequence or session_has_sequence_fields(session, formal):
            sequence_audit, sequence_issues = validate_sequence(session, formal)
            issues.extend(sequence_issues)
        if seconds>preferences['sessionMinutesMax']*60:issues.append(f"估时{seconds/60:.1f}分钟超过{preferences['sessionMinutesMax']}分钟")
        result={'key':key,'formalExercises':len(formal),'primaryExercises':len(primary),'plannedGroups':counts,
            'estimatedMinutes':round(seconds/60,2),'timeBasis':'计划休息上限+显式每组执行/专项热身/换器械+一般热身+缓冲；未验证实际速度/等待',
            'timings':timings,'status':'FAIL' if issues else 'PASS_STRUCTURE_ONLY','issues':issues}
        if 'executionBlocks' in session:
            result['executionBlocks']=block_timings
            result['timeBasis']='独立动作按休息上限，交替块按逐组无重叠时间线及各动作实际休息；完整保留专项准备、转场、一般热身和缓冲；未验证实际速度/等待'
        if sequence_audit is not None:
            result['sequenceAudit']=sequence_audit
        sessions.append(result)
        errors.extend(key+'：'+s for s in issues)
    note_audit = None
    if not is_skeleton and (notes_context is not None or 'noteResponses' in plan):
        note_audit, note_issues = validate_notes(plan, notes_context, baselines_context=baselines_context)
        errors.extend(note_issues)
    week_audit = None
    if require_week or plan_has_week_fields(plan):
        default_sets = preferences.get('regularSetsMin', 4) if is_skeleton else 0
        week_audit, week_issues = validate_week(plan, require_week=require_week, default_set_count=default_sets)
        errors.extend(week_issues)
    catalog_audit = None
    if catalog_data is not None:
        catalog_audit, catalog_issues = validate_catalog(plan, catalog_data)
        errors.extend(catalog_issues)
    ok_status = 'PASS_SKELETON_ONLY' if is_skeleton else 'PASS_STRUCTURE_ONLY'
    output = {'status':'FAIL' if errors else ok_status,'preferenceVersion':preferences['version'],
        'phoneWriteAuthorized':False,'humanAcceptance':'NOT_RUN','sessions':sessions,'errors':errors}
    if is_skeleton:
        output['stage'] = 'skeleton'
    if note_audit is not None:
        output['noteAudit'] = note_audit
    if week_audit is not None:
        output['weekAudit'] = week_audit
    if catalog_audit is not None:
        output['catalogAudit'] = catalog_audit
    return output

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('plan',type=Path)
    ap.add_argument('--preferences',type=Path,default=ROOT/'docs/training/用户训练偏好.md')
    ap.add_argument('--stage',choices=('full','skeleton'),default='full',help='校验阶段：skeleton（阶段1骨架预检）或 full（阶段2完整详表）')
    ap.add_argument('--notes-context',type=Path,help='由 xfit-read-workout-notes.py 或 xfit-coach-context.py 导出的 JSON 备注上下文')
    ap.add_argument('--baselines-context',type=Path,help='由 xfit-export-active-baselines.py 或 xfit-coach-context.py 导出的 JSON 基线上下文（用于校核加减重备注真落实）')
    ap.add_argument('--check-catalog',action='store_true',help='对照 ExerciseArtworkCatalog.json 核验每个动作的 UUID 与离线配图')
    ap.add_argument('--artwork-catalog',type=Path,default=DEFAULT_ARTWORK_CATALOG,help='动作配图目录 JSON 路径')
    ap.add_argument('--require-sequence',action='store_true',help='强制校验课内模块顺序、部位连续性与主力肌群复合下限')
    ap.add_argument('--require-week',action='store_true',help='强制校验整周跨日零重复、周核心数、隐形负荷错峰与三束平衡')
    ap.add_argument('--json-output',type=Path);args=ap.parse_args()
    text=args.preferences.read_text()
    block=re.findall(r'<!-- xfit-coach-session-constraints -->\s*```json\s*([\s\S]*?)\s*```',text)
    if len(block)!=1:raise ValueError('偏好文件须有且只有一个整课机器校验块')
    notes_context = json.loads(args.notes_context.read_text()) if args.notes_context else None
    baselines_context = json.loads(args.baselines_context.read_text()) if args.baselines_context else None
    catalog_data = json.loads(args.artwork_catalog.read_text()) if args.check_catalog else None
    result=validate(
        json.loads(args.plan.read_text()),
        json.loads(block[0]),
        notes_context=notes_context,
        require_sequence=args.require_sequence,
        require_week=args.require_week,
        stage=args.stage,
        catalog_data=catalog_data,
        baselines_context=baselines_context,
    )
    if args.json_output:
        args.json_output.parent.mkdir(parents=True,exist_ok=True)
        args.json_output.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    print(json.dumps(result,ensure_ascii=False,indent=2));return 1 if result['errors'] else 0

if __name__=='__main__':
    try:sys.exit(main())
    except (ValueError,KeyError,TypeError,OSError) as e:raise SystemExit(str(e))
