#!/usr/bin/env python3
"""Read-only review of normal coach proposals against the project's confirmed personal constraints.

This validates structure and stated time assumptions, never acceptance, physiology or permission to import.
"""
import argparse
import json
import math
from pathlib import Path
import re
import sys

ROOT=Path(__file__).resolve().parent.parent
VALID_NOTE_DISPOSITIONS = {"applied", "deferred", "needs_clarification", "non_prescription"}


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


def validate_notes(plan, notes_context):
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
    planned_exercise_ids = {
        e['catalogExerciseID'].strip().upper()
        for session in plan.get('sessions', [])
        if isinstance(session, dict)
        for e in session.get('exercises', [])
        if isinstance(e, dict) and isinstance(e.get('catalogExerciseID'), str) and e['catalogExerciseID'].strip()
    }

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


def validate(plan, preferences, notes_context=None):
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
        if not set(preferences['requiredResistanceLoadRoles'])<=roles:issues.append('常规抗阻缺少重/中/轻任务')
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
        if seconds>preferences['sessionMinutesMax']*60:issues.append(f"估时{seconds/60:.1f}分钟超过{preferences['sessionMinutesMax']}分钟")
        result={'key':key,'formalExercises':len(formal),'primaryExercises':len(primary),'plannedGroups':counts,
            'estimatedMinutes':round(seconds/60,2),'timeBasis':'计划休息上限+显式每组执行/专项热身/换器械+一般热身+缓冲；未验证实际速度/等待',
            'timings':timings,'status':'FAIL' if issues else 'PASS_STRUCTURE_ONLY','issues':issues}
        if 'executionBlocks' in session:
            result['executionBlocks']=block_timings
            result['timeBasis']='独立动作按休息上限，交替块按逐组无重叠时间线及各动作实际休息；完整保留专项准备、转场、一般热身和缓冲；未验证实际速度/等待'
        sessions.append(result)
        errors.extend(key+'：'+s for s in issues)
    note_audit = None
    if notes_context is not None or 'noteResponses' in plan:
        note_audit, note_issues = validate_notes(plan, notes_context)
        errors.extend(note_issues)
    output = {'status':'FAIL' if errors else 'PASS_STRUCTURE_ONLY','preferenceVersion':preferences['version'],
        'phoneWriteAuthorized':False,'humanAcceptance':'NOT_RUN','sessions':sessions,'errors':errors}
    if note_audit is not None:
        output['noteAudit'] = note_audit
    return output

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('plan',type=Path)
    ap.add_argument('--preferences',type=Path,default=ROOT/'docs/training/用户训练偏好.md')
    ap.add_argument('--notes-context',type=Path,help='由 xfit-read-workout-notes.py 导出的 JSON 备注上下文')
    ap.add_argument('--json-output',type=Path);args=ap.parse_args()
    text=args.preferences.read_text()
    block=re.findall(r'<!-- xfit-coach-session-constraints -->\s*```json\s*([\s\S]*?)\s*```',text)
    if len(block)!=1:raise ValueError('偏好文件须有且只有一个整课机器校验块')
    notes_context = json.loads(args.notes_context.read_text()) if args.notes_context else None
    result=validate(json.loads(args.plan.read_text()),json.loads(block[0]),notes_context=notes_context)
    if args.json_output:
        args.json_output.parent.mkdir(parents=True,exist_ok=True)
        args.json_output.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    print(json.dumps(result,ensure_ascii=False,indent=2));return 1 if result['errors'] else 0

if __name__=='__main__':
    try:sys.exit(main())
    except (ValueError,KeyError,TypeError,OSError) as e:raise SystemExit(str(e))
