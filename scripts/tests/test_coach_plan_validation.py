import copy
import importlib.util
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('coach_plan', ROOT / 'scripts/xfit-validate-coach-plan.py')
coach_plan = importlib.util.module_from_spec(spec)
spec.loader.exec_module(coach_plan)
R3 = ROOT / 'outputs/training-plan/2026-11-16-remaining-r3'


class CoachPlanValidationTests(unittest.TestCase):
    def setUp(self):
        self.preferences = {
            'version': '32-set-test', 'formalExercisesMin': 8, 'formalExercisesMax': 8,
            'primaryResistanceExercisesMin': 4, 'regularSetsMin': 4, 'prioritySetsMin': 4,
            'sessionMinutesMax': 90, 'requiredResistanceLoadRoles': ['heavy', 'moderate', 'light'],
        }
        self.plan = json.loads((R3 / 'review.json').read_text())
        self.plan['preferenceVersion'] = self.preferences['version']
        self.plan['sessions'] = [self.plan['sessions'][0]]
        session = self.plan['sessions'][0]
        curl, side_bend, situp = session['exercises'][4:7]
        hammer = copy.deepcopy(curl)
        hammer['catalogExerciseID'] = 'test-hammer-curl'
        hammer['displayName'] = '锤式弯举测试动作'
        for item in (curl, situp):
            for work_set in item['plannedSets']:
                work_set['prescription'].update(restLowerSeconds=90, restUpperSeconds=90)
        for work_set in hammer['plannedSets']:
            work_set['prescription'].update(restLowerSeconds=90, restUpperSeconds=120)
        session['exercises'].append(hammer)
        self.curl, self.side_bend, self.situp, self.hammer = [e['catalogExerciseID'] for e in (curl, side_bend, situp, hammer)]
        session['executionBlocks'] = [
            self.block(self.curl, self.situp, [0, 135, 270, 405], [60, 195, 330, 465]),
            self.block(self.hammer, self.side_bend, [0, 160, 320, 480], [60, 220, 380, 540]),
        ]

    @staticmethod
    def block(first, second, first_starts, second_starts):
        return {
            'exerciseIDs': [first, second],
            'events': [{'exerciseID': exercise_id, 'setIndex': index, 'startSeconds': start}
                       for exercise_id, starts in ((first, first_starts), (second, second_starts))
                       for index, start in enumerate(starts)],
        }

    def test_complete_32_sets_can_fit_by_alternating_without_shortening_local_recovery(self):
        sequential = copy.deepcopy(self.plan)
        sequential['sessions'][0].pop('executionBlocks')
        serial = coach_plan.validate(sequential, self.preferences)
        self.assertEqual(serial['status'], 'FAIL')
        self.assertEqual(serial['sessions'][0]['estimatedMinutes'], 95.42)

        result = coach_plan.validate(self.plan, self.preferences)
        self.assertEqual(result['status'], 'PASS_STRUCTURE_ONLY')
        session = result['sessions'][0]
        self.assertEqual(session['estimatedMinutes'], 80.92)
        self.assertEqual(sum(session['plannedGroups'].values()), 32)
        self.assertEqual(session['executionBlocks'][0]['restsByExercise'], {self.curl: [90] * 3, self.situp: [90] * 3})
        self.assertEqual(session['executionBlocks'][1]['restsByExercise'], {self.hammer: [115] * 3, self.side_bend: [75] * 3})
        self.assertEqual([block['preparationSeconds'] for block in session['executionBlocks']], [180, 180])

    def test_old_plan_without_blocks_keeps_the_entire_previous_result(self):
        plan = json.loads((R3 / 'review.json').read_text())
        preferences = dict(self.preferences, version=plan['preferenceVersion'], formalExercisesMin=6, formalExercisesMax=8, regularSetsMin=3)
        actual = coach_plan.validate(plan, preferences)
        expected = json.loads((R3 / 'validation.json').read_text())
        self.assertEqual(actual, expected)

    def test_dropped_duplicate_or_reordered_work_cannot_make_a_plan_pass(self):
        changes = [
            lambda events: events.pop(),
            lambda events: events.append(copy.deepcopy(events[0])),
            lambda events: events[1].update(setIndex=2),
        ]
        for change in changes:
            with self.subTest(change=change):
                plan = copy.deepcopy(self.plan)
                change(plan['sessions'][0]['executionBlocks'][0]['events'])
                self.assertEqual(coach_plan.validate(plan, self.preferences)['status'], 'FAIL')

    def test_overlapping_or_out_of_range_recovery_is_rejected(self):
        for first_starts, second_starts in [
            ([0, 135, 270, 405], [30, 195, 330, 465]),
            ([0, 120, 240, 360], [60, 180, 300, 420]),
            ([0, 180, 360, 540], [60, 240, 420, 600]),
        ]:
            with self.subTest(first_starts=first_starts, second_starts=second_starts):
                plan = copy.deepcopy(self.plan)
                plan['sessions'][0]['executionBlocks'][0] = self.block(self.curl, self.situp, first_starts, second_starts)
                self.assertEqual(coach_plan.validate(plan, self.preferences)['status'], 'FAIL')

    def test_unknown_warmup_and_cross_block_references_are_rejected(self):
        for kind in ('unknown', 'warmup', 'reused'):
            with self.subTest(kind=kind):
                plan = copy.deepcopy(self.plan)
                session = plan['sessions'][0]
                if kind == 'unknown':
                    session['executionBlocks'][0]['exerciseIDs'][0] = 'not-in-this-session'
                elif kind == 'warmup':
                    session['exercises'][4]['category'] = 'warmup'
                else:
                    session['executionBlocks'].append(copy.deepcopy(session['executionBlocks'][0]))
                self.assertEqual(coach_plan.validate(plan, self.preferences)['status'], 'FAIL')

    def test_invalid_event_numbers_are_rejected(self):
        for patch in ({'setIndex': -1}, {'setIndex': True}, {'setIndex': 4}, {'startSeconds': -1},
                      {'startSeconds': True}, {'startSeconds': float('nan')}, {'startSeconds': float('inf')}):
            with self.subTest(patch=patch):
                plan = copy.deepcopy(self.plan)
                plan['sessions'][0]['executionBlocks'][0]['events'][0].update(patch)
                self.assertEqual(coach_plan.validate(plan, self.preferences)['status'], 'FAIL')

    def test_booleans_are_rejected_for_overhead_buffer_and_time_estimate_numbers(self):
        for field in ('generalWarmupSeconds', 'bufferSeconds'):
            with self.subTest(session_field=field):
                plan = copy.deepcopy(self.plan)
                plan['sessions'][0][field] = True
                self.assertEqual(coach_plan.validate(plan, self.preferences)['status'], 'FAIL')
        for field in ('setSeconds', 'warmupSeconds', 'transitionSeconds'):
            with self.subTest(timing_field=field):
                plan = copy.deepcopy(self.plan)
                plan['sessions'][0]['exercises'][0]['timeEstimate'][field] = True
                self.assertEqual(coach_plan.validate(plan, self.preferences)['status'], 'FAIL')
        plan = copy.deepcopy(self.plan)
        plan['sessions'][0]['exercises'][0]['plannedSets'][0]['prescription']['repsLower'] = True
        self.assertEqual(coach_plan.validate(plan, self.preferences)['status'], 'FAIL')

    def test_pending_workout_notes_must_be_addressed_verbatim_and_without_duplicates(self):
        first_exercise_id = self.plan['sessions'][0]['exercises'][0]['catalogExerciseID']
        notes_context = {
            'pendingNotes': [
                {
                    'noteKey': 'exercise:SE-BENCH-1',
                    'scope': 'exercise',
                    'trainingLocalDay': '2026-11-30',
                    'exerciseID': first_exercise_id,
                    'exerciseName': 'Smith Bench Press',
                    'noteText': '下次起始量可以加2.5kg',
                },
                {
                    'noteKey': 'session:S-CHEST-1',
                    'scope': 'session',
                    'trainingLocalDay': '2026-11-30',
                    'sessionTitle': '胸部专项',
                    'noteText': '右肩略紧，热身拉长',
                },
                {
                    'noteKey': 'exercise:SE-UNPLANNED-1',
                    'scope': 'exercise',
                    'trainingLocalDay': '2026-09-18',
                    'exerciseID': '00000000-0000-4000-8000-000000000999',
                    'exerciseName': '绳索髋后拉',
                    'noteText': '不喜欢这个动作，手疼',
                },
            ]
        }

        missing = coach_plan.validate(copy.deepcopy(self.plan), self.preferences, notes_context=notes_context)
        self.assertEqual(missing['status'], 'FAIL')
        self.assertEqual(missing['noteAudit']['requiredPendingCount'], 2)
        self.assertEqual(set(missing['noteAudit']['missingNoteKeys']), {'exercise:SE-BENCH-1', 'session:S-CHEST-1'})

        addressed = copy.deepcopy(self.plan)
        addressed['noteResponses'] = [
            {
                'noteKey': 'exercise:SE-BENCH-1',
                'originalNote': '下次起始量可以加2.5kg',
                'disposition': 'applied',
                'actionSummary': '首组由25调至27.5，整组顺移27.5/32.5/37.5/42.5（顶组条件守40）',
            },
            {
                'noteKey': 'session:S-CHEST-1',
                'originalNote': '右肩略紧，热身拉长',
                'disposition': 'applied',
                'actionSummary': '增加肩袖准备组并放缓首组节奏',
            },
            {
                'noteKey': 'exercise:SE-UNPLANNED-1',
                'originalNote': '不喜欢这个动作，手疼',
                'disposition': 'applied',
                'actionSummary': '按本人手疼备注，本课未安排该动作',
            },
        ]
        passed = coach_plan.validate(addressed, self.preferences, notes_context=notes_context)
        self.assertEqual(passed['status'], 'PASS_STRUCTURE_ONLY')
        self.assertEqual(passed['noteAudit']['status'], 'PASS')
        self.assertEqual(passed['noteAudit']['requiredPendingCount'], 2)
        self.assertEqual(passed['noteAudit']['addressedCount'], 2)
        self.assertEqual(passed['noteAudit']['totalResponses'], 3)

        misquoted = copy.deepcopy(addressed)
        misquoted['noteResponses'][0]['originalNote'] = '改写后的假备注'
        self.assertEqual(coach_plan.validate(misquoted, self.preferences, notes_context=notes_context)['status'], 'FAIL')

        duplicated = copy.deepcopy(addressed)
        duplicated['noteResponses'].append(copy.deepcopy(duplicated['noteResponses'][0]))
        self.assertEqual(coach_plan.validate(duplicated, self.preferences, notes_context=notes_context)['status'], 'FAIL')

        bad_disposition = copy.deepcopy(addressed)
        bad_disposition['noteResponses'][0]['disposition'] = 'ignored'
        self.assertEqual(coach_plan.validate(bad_disposition, self.preferences, notes_context=notes_context)['status'], 'FAIL')


if __name__ == '__main__':
    unittest.main()
