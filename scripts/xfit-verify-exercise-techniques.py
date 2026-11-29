#!/usr/bin/env python3
import argparse
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return json.loads(Path(path).read_text())


def has_lines(value):
    return isinstance(value, list) and bool(value) and all(isinstance(line, str) and line.strip() for line in value)


def require_partition(expected, written, unresolved, label):
    if set(written) & set(unresolved):
        raise ValueError(f'{label} 的已完成和待核对条目有重复。')
    if set(expected) != set(written) | set(unresolved):
        missing = set(expected) - set(written) - set(unresolved)
        extra = (set(written) | set(unresolved)) - set(expected)
        raise ValueError(f'{label} 动作身份不一致。缺少 {sorted(missing)}。多出 {sorted(extra)}。')
    if any(not isinstance(reason, str) or not reason.strip() for reason in unresolved.values()):
        raise ValueError(f'{label} 有待核对条目缺少原因。')


def verify(technique, personal, external):
    personal_rows = {entry['id'].upper(): entry for entry in personal['exercises'] if not entry['isArchived']}
    external_rows = {entry['sourceID']: entry for entry in external['entries']}
    require_partition(personal_rows, technique['personal'], technique['unresolvedPersonal'], '个人库')
    require_partition(external_rows, technique['external'], technique['unresolvedExternal'], '扩展库')
    if technique['externalCommit'] != external['commit']:
        raise ValueError('扩展库及教学资料的来源版本不一致。')
    for key, entry in technique['personal'].items():
        original = personal_rows[key]
        if original['rawName'] not in entry['names'] or original['equipment'] != entry['equipment']:
            raise ValueError(f'个人动作名称或器械不一致。{key}')
        if not entry['title'].strip() or not all(has_lines(entry['guide'][section]) for section in ('steps', 'details', 'cautions')):
            raise ValueError(f'个人动作说明有缺项。{key}')
    for key, entry in technique['external'].items():
        original = external_rows[key]
        verification = entry.get('verifiedDemonstration')
        if original['reviewNote'] and (verification is None or not has_lines(entry.get('steps'))):
            raise ValueError(f'待核对条目缺少同来源 ID 的示范证据和独立步骤。{key}')
        if verification is not None and (
            not re.fullmatch(rf'videos/{re.escape(key)}-[A-Za-z0-9]+\.gif', verification['sourcePath'])
            or not re.fullmatch(r'[a-f0-9]{64}', verification['sha256'])
            or not isinstance(verification['frames'], int) or verification['frames'] < 2
            or not verification['observation'].strip()
        ):
            raise ValueError(f'示范证据缺项或与固定来源 ID 不一致。{key}')
        if not all(has_lines(lines) for lines in (entry.get('steps', original['stepsZH']), entry['details'], entry['cautions'])):
            raise ValueError(f'扩展库动作说明有缺项。{key}')


def main():
    parser = argparse.ArgumentParser(description='核对动作说明覆盖和精确身份。输出待核对数，即使结构验证通过也不把它们算为已完成。')
    parser.add_argument('personal_snapshot', type=Path, help='含既有活动动作 UUID、名称及器械的只读目录快照。')
    parser.add_argument('--catalog', type=Path, default=ROOT / 'FitnessApp/Resources/ExerciseTechniqueCatalog.json')
    args = parser.parse_args()
    technique = read(args.catalog)
    verify(technique, read(args.personal_snapshot), read(ROOT / 'FitnessApp/Resources/ExternalExerciseCatalog.json'))
    print(json.dumps({key: len(technique[key]) for key in ('personal', 'unresolvedPersonal', 'external', 'unresolvedExternal')}))


if __name__ == '__main__':
    main()
