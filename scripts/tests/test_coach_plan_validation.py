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

    @staticmethod
    def make_exercise(ex_id, name, *, category='resistance', primary_target=False, load_role='moderate',
                      priority=False, muscle_group='chest', movement_pattern='horizontal_push',
                      block_role=None, stability_demand=None, is_chest_fly=False,
                      shoulder_head=None, load_tags=None, rest_seconds=90, set_seconds=45):
        item = {
            'catalogExerciseID': ex_id,
            'displayName': name,
            'category': category,
            'primaryTarget': primary_target,
            'loadRole': load_role,
            'priority': priority,
            'task': f'{name} 任务说明',
            'evidenceNote': '近期同口径可比',
            'loadGuidance': '按同口径执行',
            'muscleGroup': muscle_group,
            'movementPattern': movement_pattern,
            'timeEstimate': {'setSeconds': set_seconds, 'warmupSeconds': 30, 'transitionSeconds': 30},
            'plannedSets': [
                {
                    'weight': 20.0,
                    'reps': 10,
                    'weightSide': 'single',
                    'repsSide': 'bilateral',
                    'prescription': {
                        'repsLower': 8,
                        'repsUpper': 12,
                        'restLowerSeconds': rest_seconds,
                        'restUpperSeconds': rest_seconds,
                    },
                }
                for _ in range(4)
            ],
        }
        if block_role is not None:
            item['blockRole'] = block_role
        if stability_demand is not None:
            item['stabilityDemand'] = stability_demand
        if is_chest_fly:
            item['isChestFly'] = True
        if shoulder_head is not None:
            item['shoulderHead'] = shoulder_head
        if load_tags is not None:
            item['loadTags'] = load_tags
        return item

    def make_valid_upper_composite_plan(self):
        return {
            'preferenceVersion': self.preferences['version'],
            'sessions': [
                {
                    'key': '2026-12-18-upper-composite',
                    'sessionType': 'composite',
                    'primaryMuscleGroups': ['chest', 'back', 'shoulders'],
                    'generalWarmupSeconds': 300,
                    'bufferSeconds': 300,
                    'exercises': [
                        self.make_exercise(
                            'ex-core-1', '死虫式', category='core', load_role='light',
                            muscle_group='core', movement_pattern='core_stability',
                            block_role='opening_core_stability', rest_seconds=60, set_seconds=40,
                        ),
                        self.make_exercise(
                            'ex-chest-1', '史密斯平卧推', primary_target=True, load_role='heavy',
                            priority=True, muscle_group='chest', movement_pattern='horizontal_push',
                            rest_seconds=105,
                        ),
                        self.make_exercise(
                            'ex-chest-2', '上斜哑铃卧推', primary_target=True, load_role='moderate',
                            muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=105,
                        ),
                        self.make_exercise(
                            'ex-back-1', '双滑轮高位下拉', primary_target=True, load_role='heavy',
                            priority=True, muscle_group='back', movement_pattern='vertical_pull',
                            rest_seconds=105,
                        ),
                        self.make_exercise(
                            'ex-back-2', '双滑轮低位划船', primary_target=True, load_role='moderate',
                            muscle_group='back', movement_pattern='horizontal_pull', rest_seconds=105,
                        ),
                        self.make_exercise(
                            'ex-shoulder-1', '坐姿哑铃肩推', primary_target=True, load_role='moderate',
                            priority=True, muscle_group='shoulders', movement_pattern='vertical_push',
                            rest_seconds=105,
                        ),
                        self.make_exercise(
                            'ex-shoulder-2', '站姿双臂哑铃侧平举', primary_target=True, load_role='light',
                            muscle_group='shoulders', movement_pattern='isolation', rest_seconds=75,
                        ),
                        self.make_exercise(
                            'ex-core-2', '负重仰卧起坐', category='core', load_role='light',
                            muscle_group='core', movement_pattern='core_loaded',
                            block_role='core_consolidation', rest_seconds=60, set_seconds=40,
                        ),
                    ],
                }
            ],
        }

    def test_valid_upper_composite_with_pull_buffer_and_opening_core_passes(self):
        plan = self.make_valid_upper_composite_plan()
        result = coach_plan.validate(plan, self.preferences, require_sequence=True)
        self.assertEqual(result['status'], 'PASS_STRUCTURE_ONLY', result['errors'])
        audit = result['sessions'][0]['sequenceAudit']
        self.assertEqual(audit['status'], 'PASS')
        self.assertEqual(audit['moduleFlow'], ['opening_core_stability', 'chest', 'back', 'shoulders', 'core'])
        self.assertEqual(audit['countsByMuscleGroup'], {'core': 2, 'chest': 2, 'back': 2, 'shoulders': 2})

    def test_valid_chest_specialty_with_two_shoulders_and_two_core_passes(self):
        plan = {
            'preferenceVersion': self.preferences['version'],
            'sessions': [
                {
                    'key': '2026-12-14-chest-specialty',
                    'sessionType': 'specialty',
                    'generalWarmupSeconds': 300,
                    'bufferSeconds': 300,
                    'exercises': [
                        self.make_exercise(
                            'c-core-1', '弹力带抗旋转推', category='core', load_role='light',
                            muscle_group='core', movement_pattern='core_stability',
                            block_role='opening_core_stability', rest_seconds=60, set_seconds=40,
                        ),
                        self.make_exercise('c-1', '史密斯平卧推', primary_target=True, load_role='heavy', priority=True, muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=105),
                        self.make_exercise('c-2', '史密斯上斜卧推', primary_target=True, load_role='moderate', muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=105),
                        self.make_exercise('c-3', '器械下斜卧推', primary_target=True, load_role='moderate', muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=90),
                        self.make_exercise('c-4', '蝴蝶机夹胸', primary_target=True, load_role='light', muscle_group='chest', movement_pattern='isolation', rest_seconds=75),
                        self.make_exercise('s-1', '器械坐姿侧平举', load_role='light', muscle_group='shoulders', movement_pattern='isolation', rest_seconds=75),
                        self.make_exercise('s-2', '绳索反向飞鸟', load_role='light', muscle_group='shoulders', movement_pattern='isolation', rest_seconds=75),
                        self.make_exercise('c-core-2', '负重仰卧起坐', category='core', load_role='light', muscle_group='core', movement_pattern='core_loaded', block_role='core_consolidation', rest_seconds=60, set_seconds=40),
                    ],
                }
            ],
        }
        result = coach_plan.validate(plan, self.preferences, require_sequence=True)
        self.assertEqual(result['status'], 'PASS_STRUCTURE_ONLY', result['errors'])
        self.assertEqual(result['sessions'][0]['sequenceAudit']['countsByMuscleGroup'], {'core': 2, 'chest': 4, 'shoulders': 2})

        # Specialty 1-exercise fragment (replace s-2 with single triceps isolation) is rejected
        frag = copy.deepcopy(plan)
        frag['sessions'][0]['exercises'][6] = self.make_exercise(
            'tri-frag', '绳索下压', load_role='light', muscle_group='triceps', movement_pattern='isolation', rest_seconds=75
        )
        res_frag = coach_plan.validate(frag, self.preferences, require_sequence=True)
        self.assertEqual(res_frag['status'], 'FAIL')
        joined = '\n'.join(res_frag['errors'])
        self.assertIn('专项课部位 shoulders 仅安排 1 个动作', joined)
        self.assertIn('专项课部位 triceps 仅安排 1 个动作', joined)

    def test_require_sequence_rejects_missing_metadata(self):
        result = coach_plan.validate(copy.deepcopy(self.plan), self.preferences, require_sequence=True)
        self.assertEqual(result['status'], 'FAIL')
        self.assertTrue(any('sessionType' in err for err in result['errors']))
        self.assertTrue(any('muscleGroup' in err for err in result['errors']))

    def test_split_shoulder_block_and_shoulder_press_into_bench_press_are_rejected(self):
        plan = self.make_valid_upper_composite_plan()
        ex = plan['sessions'][0]['exercises']
        plan['sessions'][0]['exercises'] = [ex[0], ex[5], ex[1], ex[2], ex[3], ex[4], ex[6], ex[7]]
        result = coach_plan.validate(plan, self.preferences, require_sequence=True)
        self.assertEqual(result['status'], 'FAIL')
        joined = '\n'.join(result['errors'])
        self.assertIn('同部位动作被拆散：shoulders', joined)
        self.assertIn('垂直推（如肩推）不能在缺少拉类拮抗缓冲时排在水平推（如卧推）之前', joined)

    def test_horizontal_push_directly_into_vertical_push_without_pull_buffer_is_rejected(self):
        plan = self.make_valid_upper_composite_plan()
        ex = plan['sessions'][0]['exercises']
        plan['sessions'][0]['exercises'] = [ex[0], ex[1], ex[2], ex[5], ex[6], ex[3], ex[4], ex[7]]
        result = coach_plan.validate(plan, self.preferences, require_sequence=True)
        self.assertEqual(result['status'], 'FAIL')
        self.assertTrue(any('水平推与垂直推之间须安排拉类动作拮抗缓冲' in err for err in result['errors']))

    def test_synergist_isolation_and_loaded_core_before_compounds_are_rejected(self):
        plan_intra = self.make_valid_upper_composite_plan()
        ex = plan_intra['sessions'][0]['exercises']
        ex[5], ex[6] = ex[6], ex[5]
        res_intra = coach_plan.validate(plan_intra, self.preferences, require_sequence=True)
        self.assertEqual(res_intra['status'], 'FAIL')
        self.assertTrue(any('同部位 shoulders 的单关节孤立动作不应排在复合主项之前' in err for err in res_intra['errors']))

        plan_tri = self.make_valid_upper_composite_plan()
        plan_tri['sessions'][0]['exercises'][0] = self.make_exercise(
            'tri-1', '绳索下压', load_role='light', muscle_group='triceps', movement_pattern='isolation', rest_seconds=60
        )
        plan_tri['sessions'][0]['exercises'][7] = self.make_exercise(
            'tri-2', '绳索过顶臂屈伸', load_role='light', muscle_group='triceps', movement_pattern='isolation', rest_seconds=60
        )
        res_tri = coach_plan.validate(plan_tri, self.preferences, require_sequence=True)
        self.assertEqual(res_tri['status'], 'FAIL')
        self.assertTrue(any('三头孤立动作不能排在推举类复合主项之前' in err for err in res_tri['errors']))

        plan_bi = self.make_valid_upper_composite_plan()
        plan_bi['sessions'][0]['exercises'][0] = self.make_exercise(
            'bi-1', '绳索弯举', load_role='light', muscle_group='biceps', movement_pattern='isolation', rest_seconds=60
        )
        plan_bi['sessions'][0]['exercises'][7] = self.make_exercise(
            'bi-2', '哑铃锤式弯举', load_role='light', muscle_group='biceps', movement_pattern='isolation', rest_seconds=60
        )
        res_bi = coach_plan.validate(plan_bi, self.preferences, require_sequence=True)
        self.assertEqual(res_bi['status'], 'FAIL')
        self.assertTrue(any('二头孤立动作不能排在拉类复合主项之前' in err for err in res_bi['errors']))

        plan_core = self.make_valid_upper_composite_plan()
        plan_core['sessions'][0]['exercises'][0] = self.make_exercise(
            'core-loaded-first', '负重仰卧起坐A', category='core', load_role='light',
            muscle_group='core', movement_pattern='core_loaded', rest_seconds=60, set_seconds=40,
        )
        res_core = coach_plan.validate(plan_core, self.preferences, require_sequence=True)
        self.assertEqual(res_core['status'], 'FAIL')
        self.assertTrue(any('高负荷负重核心不应排在首个复合主项之前' in err for err in res_core['errors']))

    def test_composite_primary_muscle_requires_at_least_two_exercises_and_one_compound(self):
        plan_frag = self.make_valid_upper_composite_plan()
        plan_frag['sessions'][0]['exercises'][2] = self.make_exercise(
            'ex-shoulder-extra', '哑铃反向飞鸟', primary_target=True, load_role='light',
            muscle_group='shoulders', movement_pattern='isolation', rest_seconds=75,
        )
        ex = plan_frag['sessions'][0]['exercises']
        plan_frag['sessions'][0]['exercises'] = [ex[0], ex[1], ex[3], ex[4], ex[5], ex[6], ex[2], ex[7]]
        res_frag = coach_plan.validate(plan_frag, self.preferences, require_sequence=True)
        self.assertEqual(res_frag['status'], 'FAIL')
        self.assertTrue(any('综合课部位 chest 仅安排 1 个动作' in err for err in res_frag['errors']))

        plan_no_compound = self.make_valid_upper_composite_plan()
        plan_no_compound['sessions'][0]['exercises'][5]['movementPattern'] = 'isolation'
        res_nc = coach_plan.validate(plan_no_compound, self.preferences, require_sequence=True)
        self.assertEqual(res_nc['status'], 'FAIL')
        self.assertTrue(any('综合课主力肌群 shoulders 缺少复合型动作' in err for err in res_nc['errors']))

    def test_alternating_block_must_be_adjacent_and_misplaced_opening_core_is_rejected(self):
        plan_non_adj = self.make_valid_upper_composite_plan()
        plan_non_adj['sessions'][0]['executionBlocks'] = [
            self.block('ex-shoulder-1', 'ex-core-2', [0, 150, 300, 450], [60, 210, 360, 510]),
        ]
        for s in plan_non_adj['sessions'][0]['exercises'][5]['plannedSets']:
            s['prescription'].update(restLowerSeconds=90, restUpperSeconds=120)
        for s in plan_non_adj['sessions'][0]['exercises'][7]['plannedSets']:
            s['prescription'].update(restLowerSeconds=90, restUpperSeconds=120)
        res_non_adj = coach_plan.validate(plan_non_adj, self.preferences, require_sequence=True)
        self.assertEqual(res_non_adj['status'], 'FAIL')
        self.assertTrue(any('两个动作在菜单中须直接相邻' in err for err in res_non_adj['errors']))

        plan_adj = self.make_valid_upper_composite_plan()
        for s in plan_adj['sessions'][0]['exercises'][6]['plannedSets']:
            s['prescription'].update(restLowerSeconds=75, restUpperSeconds=115)
        for s in plan_adj['sessions'][0]['exercises'][7]['plannedSets']:
            s['prescription'].update(restLowerSeconds=60, restUpperSeconds=115)
        plan_adj['sessions'][0]['executionBlocks'] = [
            self.block('ex-shoulder-2', 'ex-core-2', [0, 150, 300, 450], [60, 210, 360, 510]),
        ]
        res_adj = coach_plan.validate(plan_adj, self.preferences, require_sequence=True)
        self.assertEqual(res_adj['status'], 'PASS_STRUCTURE_ONLY', res_adj['errors'])

        plan_mid_open = self.make_valid_upper_composite_plan()
        ex = plan_mid_open['sessions'][0]['exercises']
        plan_mid_open['sessions'][0]['exercises'] = [ex[1], ex[2], ex[0], ex[3], ex[4], ex[5], ex[6], ex[7]]
        res_mid = coach_plan.validate(plan_mid_open, self.preferences, require_sequence=True)
        self.assertEqual(res_mid['status'], 'FAIL')
        self.assertTrue(any('opening_core_stability 须排在首个主力抗阻动作之前' in err for err in res_mid['errors']))

    def test_stability_gradient_and_single_chest_fly_cap_are_enforced(self):
        # Back specialty with supported horizontal_pull placed before free_axial barbell row -> FAIL
        back_plan = {
            'preferenceVersion': self.preferences['version'],
            'sessions': [
                {
                    'key': '2026-12-16-back',
                    'sessionType': 'specialty',
                    'generalWarmupSeconds': 300,
                    'bufferSeconds': 300,
                    'exercises': [
                        self.make_exercise('b-c1', '死虫式', category='core', load_role='light', muscle_group='core', movement_pattern='core_stability', block_role='opening_core_stability', rest_seconds=60, set_seconds=40),
                        self.make_exercise('b-1', '高位下拉', primary_target=True, load_role='heavy', priority=True, muscle_group='back', movement_pattern='vertical_pull', stability_demand='supported_compound', rest_seconds=105),
                        self.make_exercise('b-2', '低位滑轮划船', primary_target=True, load_role='moderate', muscle_group='back', movement_pattern='horizontal_pull', stability_demand='supported_compound', rest_seconds=105),
                        self.make_exercise('b-3', '杠铃划船', primary_target=True, load_role='heavy', muscle_group='back', movement_pattern='horizontal_pull', stability_demand='free_axial', rest_seconds=105),
                        self.make_exercise('b-4', '俯身直臂下拉', primary_target=True, load_role='light', muscle_group='back', movement_pattern='isolation', stability_demand='isolation', rest_seconds=75),
                        self.make_exercise('b-s1', '史密斯肩推', load_role='moderate', muscle_group='shoulders', movement_pattern='vertical_push', stability_demand='supported_compound', shoulder_head='anterior', rest_seconds=90),
                        self.make_exercise('b-s2', '面拉', load_role='light', muscle_group='shoulders', movement_pattern='isolation', stability_demand='isolation', shoulder_head='posterior', rest_seconds=75),
                        self.make_exercise('b-c2', '侧屈山羊挺身', category='core', load_role='light', muscle_group='core', movement_pattern='core_loaded', block_role='core_consolidation', rest_seconds=60, set_seconds=40),
                    ],
                }
            ],
        }
        res_bad = coach_plan.validate(back_plan, self.preferences, require_sequence=True)
        self.assertEqual(res_bad['status'], 'FAIL')
        self.assertTrue(any('自由重量轴向主项（杠铃划船）应排在固定/支撑器械复合动作之前' in err for err in res_bad['errors']))

        # Swapping barbell row before machine low row passes
        ex = back_plan['sessions'][0]['exercises']
        ex[2], ex[3] = ex[3], ex[2]
        res_ok = coach_plan.validate(back_plan, self.preferences, require_sequence=True)
        self.assertEqual(res_ok['status'], 'PASS_STRUCTURE_ONLY', res_ok['errors'])

        # Chest specialty with 2 chest flies fails
        chest_two_fly = {
            'preferenceVersion': self.preferences['version'],
            'sessions': [
                {
                    'key': '2026-12-14-chest',
                    'sessionType': 'specialty',
                    'generalWarmupSeconds': 300,
                    'bufferSeconds': 300,
                    'exercises': [
                        self.make_exercise('cf-c1', '抗旋转推', category='core', load_role='light', muscle_group='core', movement_pattern='core_stability', block_role='opening_core_stability', rest_seconds=60, set_seconds=40),
                        self.make_exercise('cf-1', '史密斯平卧推', primary_target=True, load_role='heavy', priority=True, muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=105),
                        self.make_exercise('cf-2', '史密斯上斜卧推', primary_target=True, load_role='moderate', muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=105),
                        self.make_exercise('cf-3', '蝴蝶机夹胸', primary_target=True, load_role='light', muscle_group='chest', movement_pattern='isolation', is_chest_fly=True, rest_seconds=75),
                        self.make_exercise('cf-4', '站姿绳索夹胸', primary_target=True, load_role='light', muscle_group='chest', movement_pattern='isolation', is_chest_fly=True, rest_seconds=75),
                        self.make_exercise('cf-s1', '器械侧平举', load_role='light', muscle_group='shoulders', movement_pattern='isolation', rest_seconds=75),
                        self.make_exercise('cf-s2', '绳索反向飞鸟', load_role='light', muscle_group='shoulders', movement_pattern='isolation', rest_seconds=75),
                        self.make_exercise('cf-c2', '负重仰卧起坐', category='core', load_role='light', muscle_group='core', movement_pattern='core_loaded', block_role='core_consolidation', rest_seconds=60, set_seconds=40),
                    ],
                }
            ],
        }
        res_fly = coach_plan.validate(chest_two_fly, self.preferences, require_sequence=True)
        self.assertEqual(res_fly['status'], 'FAIL')
        self.assertTrue(any('单课胸部夹胸类动作至多安排 1 个' in err for err in res_fly['errors']))

    def make_valid_full_upper_week(self):
        return {
            'preferenceVersion': self.preferences['version'],
            'weekConstraints': {
                'weekType': 'upper',
                'noRepeatMuscleGroups': ['shoulders'],
                'minDistinctCoreExercises': 4,
                'minShoulderSetsPerHead': 8,
            },
            'cardioDays': [
                {'localDay': '2026-12-15', 'activity': 'indoor_cycling'},
                {'localDay': '2026-12-17', 'activity': 'elliptical'},
            ],
            'sessions': [
                {
                    'key': '2026-12-14-mon-chest',
                    'localDay': '2026-12-14',
                    'sessionType': 'specialty',
                    'generalWarmupSeconds': 300,
                    'bufferSeconds': 300,
                    'exercises': [
                        self.make_exercise('w-core-1', '弹力带抗旋转推', category='core', load_role='light', muscle_group='core', movement_pattern='core_stability', block_role='opening_core_stability', rest_seconds=60, set_seconds=40),
                        self.make_exercise('w-ch-1', '史密斯平卧推', primary_target=True, load_role='heavy', priority=True, muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=105),
                        self.make_exercise('w-ch-2', '史密斯上斜卧推', primary_target=True, load_role='moderate', muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=105),
                        self.make_exercise('w-ch-3', '器械下斜卧推', primary_target=True, load_role='moderate', muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=90),
                        self.make_exercise('w-ch-4', '蝴蝶机夹胸', primary_target=True, load_role='light', muscle_group='chest', movement_pattern='isolation', is_chest_fly=True, rest_seconds=75),
                        self.make_exercise('w-sh-1', '器械坐姿侧平举', load_role='light', muscle_group='shoulders', movement_pattern='isolation', shoulder_head='lateral', rest_seconds=75),
                        self.make_exercise('w-sh-2', '反向蝴蝶机', load_role='light', muscle_group='shoulders', movement_pattern='isolation', shoulder_head='posterior', rest_seconds=75),
                        self.make_exercise('w-core-2', '负重仰卧起坐', category='core', load_role='light', muscle_group='core', movement_pattern='core_loaded', block_role='core_consolidation', rest_seconds=60, set_seconds=40),
                    ],
                },
                {
                    'key': '2026-12-16-wed-back',
                    'localDay': '2026-12-16',
                    'sessionType': 'specialty',
                    'generalWarmupSeconds': 300,
                    'bufferSeconds': 300,
                    'exercises': [
                        self.make_exercise('w-core-3', '死虫式', category='core', load_role='light', muscle_group='core', movement_pattern='core_stability', block_role='opening_core_stability', rest_seconds=60, set_seconds=40),
                        self.make_exercise('w-bk-1', '双滑轮高位下拉', primary_target=True, load_role='heavy', priority=True, muscle_group='back', movement_pattern='vertical_pull', stability_demand='supported_compound', rest_seconds=105),
                        self.make_exercise('w-bk-2', '杠铃划船', primary_target=True, load_role='heavy', muscle_group='back', movement_pattern='horizontal_pull', stability_demand='free_axial', rest_seconds=105),
                        self.make_exercise('w-bk-3', '低位滑轮划船', primary_target=True, load_role='moderate', muscle_group='back', movement_pattern='horizontal_pull', stability_demand='supported_compound', rest_seconds=90),
                        self.make_exercise('w-bk-4', '站姿俯身直臂下拉', primary_target=True, load_role='light', muscle_group='back', movement_pattern='isolation', rest_seconds=75),
                        self.make_exercise('w-sh-3', '史密斯肩推', load_role='moderate', muscle_group='shoulders', movement_pattern='vertical_push', shoulder_head='anterior', rest_seconds=105),
                        self.make_exercise('w-sh-4', '面拉', load_role='light', muscle_group='shoulders', movement_pattern='isolation', shoulder_head='posterior', rest_seconds=75),
                        self.make_exercise('w-core-4', '侧屈山羊挺身', category='core', load_role='light', muscle_group='core', movement_pattern='core_loaded', block_role='core_consolidation', rest_seconds=60, set_seconds=40),
                    ],
                },
                {
                    'key': '2026-12-18-fri-composite',
                    'localDay': '2026-12-18',
                    'sessionType': 'composite',
                    'primaryMuscleGroups': ['chest', 'back', 'shoulders'],
                    'generalWarmupSeconds': 300,
                    'bufferSeconds': 300,
                    'exercises': [
                        self.make_exercise('w-core-5', '侧平板支撑', category='core', load_role='light', muscle_group='core', movement_pattern='core_stability', block_role='opening_core_stability', rest_seconds=60, set_seconds=40),
                        self.make_exercise('w-ch-5', '上斜哑铃卧推', primary_target=True, load_role='heavy', priority=True, muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=105),
                        self.make_exercise('w-ch-6', '器械坐姿推胸', primary_target=True, load_role='moderate', muscle_group='chest', movement_pattern='horizontal_push', rest_seconds=90),
                        self.make_exercise('w-bk-5', '辅助引体向上', primary_target=True, load_role='heavy', priority=True, muscle_group='back', movement_pattern='vertical_pull', rest_seconds=105),
                        self.make_exercise('w-bk-6', '双滑轮低位划船', primary_target=True, load_role='moderate', muscle_group='back', movement_pattern='horizontal_pull', rest_seconds=90),
                        self.make_exercise('w-sh-5', '坐姿哑铃肩推', primary_target=True, load_role='moderate', priority=True, muscle_group='shoulders', movement_pattern='vertical_push', shoulder_head='anterior', rest_seconds=105),
                        self.make_exercise('w-sh-6', '站姿双臂哑铃侧平举', primary_target=True, load_role='light', muscle_group='shoulders', movement_pattern='isolation', shoulder_head='lateral', rest_seconds=75),
                        self.make_exercise('w-core-6', '卷腹', category='core', load_role='light', muscle_group='core', movement_pattern='core_loaded', block_role='core_consolidation', rest_seconds=60, set_seconds=40),
                    ],
                },
            ],
        }

    def test_valid_full_upper_week_passes_sequence_and_week_gates(self):
        plan = self.make_valid_full_upper_week()
        result = coach_plan.validate(plan, self.preferences, require_sequence=True, require_week=True)
        self.assertEqual(result['status'], 'PASS_STRUCTURE_ONLY', result['errors'])
        wa = result['weekAudit']
        self.assertEqual(wa['status'], 'PASS')
        self.assertEqual(wa['distinctCoreExercises'], 6)
        self.assertEqual(wa['repeatedExercises'], [])
        self.assertEqual(wa['shoulderSetsByHead'], {'anterior': 8, 'lateral': 8, 'posterior': 8})
        self.assertEqual(wa['pushToPullRatio'], 1.25)

    def test_week_gate_rejects_cross_day_shoulder_repeat_low_core_head_imbalance_and_hidden_fatigue(self):
        # 1. Cross-day repeated shoulder exercise + head imbalance
        plan_dup = self.make_valid_full_upper_week()
        plan_dup['sessions'][2]['exercises'][6]['catalogExerciseID'] = 'w-sh-1'
        plan_dup['sessions'][1]['exercises'][6]['shoulderHead'] = 'lateral'  # drops posterior to 4 < 8
        res_dup = coach_plan.validate(plan_dup, self.preferences, require_sequence=True, require_week=True)
        self.assertEqual(res_dup['status'], 'FAIL')
        joined = '\n'.join(res_dup['errors'])
        self.assertIn('整周 shoulders 动作跨日重复', joined)
        self.assertIn('整周肩部 posterior 束直接工作组仅 4 组', joined)

        # 2. Fewer than 4 distinct core exercises across week -> FAIL unless coreExceptionReason is set
        plan_core = self.make_valid_full_upper_week()
        for s in plan_core['sessions']:
            s['exercises'][0]['catalogExerciseID'] = 'shared-core-1'
            s['exercises'][7]['catalogExerciseID'] = 'shared-core-2'
        res_core_fail = coach_plan.validate(plan_core, self.preferences, require_sequence=True, require_week=True)
        self.assertEqual(res_core_fail['status'], 'FAIL')
        self.assertTrue(any('整周不同腹部动作仅 2 个' in err for err in res_core_fail['errors']))

        plan_core['weekConstraints']['coreExceptionReason'] = '旅行周已确认腹部目标例外'
        res_core_ok = coach_plan.validate(plan_core, self.preferences, require_sequence=True, require_week=True)
        self.assertEqual(res_core_ok['status'], 'PASS_STRUCTURE_ONLY', res_core_ok['errors'])

        # 3. Consecutive spinal_axial days + calf_impact adjacent to jump_rope -> FAIL
        plan_fatigue = self.make_valid_full_upper_week()
        plan_fatigue['sessions'][0]['localDay'] = '2026-12-15'  # now 1 day before Wed spinal_axial (12-16)
        plan_fatigue['sessions'][0]['loadTags'] = ['spinal_axial', 'calf_impact']
        plan_fatigue['cardioDays'][0] = {'localDay': '2026-12-16', 'activity': 'jump_rope'}
        res_fat = coach_plan.validate(plan_fatigue, self.preferences, require_sequence=True, require_week=True)
        self.assertEqual(res_fat['status'], 'FAIL')
        joined_fat = '\n'.join(res_fat['errors'])
        self.assertIn('脊柱轴向负重课 2026-12-15', joined_fat)
        self.assertIn('提踵负荷 2026-12-15', joined_fat)

    def test_skeleton_stage_validates_structure_and_week_without_planned_sets_or_timings(self):
        full = self.make_valid_full_upper_week()
        skeleton = copy.deepcopy(full)
        for s in skeleton['sessions']:
            s.pop('generalWarmupSeconds', None)
            s.pop('bufferSeconds', None)
            for e in s['exercises']:
                for field in ('plannedSets', 'timeEstimate', 'task', 'evidenceNote', 'loadGuidance'):
                    e.pop(field, None)

        res_ok = coach_plan.validate(skeleton, self.preferences, require_week=True, stage='skeleton')
        self.assertEqual(res_ok['status'], 'PASS_SKELETON_ONLY', res_ok['errors'])
        self.assertEqual(res_ok['stage'], 'skeleton')
        self.assertEqual(res_ok['weekAudit']['shoulderSetsByHead'], {'anterior': 8, 'lateral': 8, 'posterior': 8})

        # Bad skeleton (shoulder press directly before bench press) is caught at stage 1
        bad = copy.deepcopy(skeleton)
        ex = bad['sessions'][2]['exercises']
        bad['sessions'][2]['exercises'] = [ex[0], ex[5], ex[1], ex[2], ex[3], ex[4], ex[6], ex[7]]
        res_bad = coach_plan.validate(bad, self.preferences, require_week=True, stage='skeleton')
        self.assertEqual(res_bad['status'], 'FAIL')
        joined = '\n'.join(res_bad['errors'])
        self.assertIn('同部位动作被拆散：shoulders', joined)
        self.assertIn('垂直推（如肩推）不能在缺少拉类拮抗缓冲时排在水平推（如卧推）之前', joined)

    def test_catalog_check_verifies_real_artwork_catalog_and_rejects_unknown_or_unmapped(self):
        real_catalog = json.loads((ROOT / 'FitnessApp/Resources/ExerciseArtworkCatalog.json').read_text(encoding='utf-8'))
        plan = self.make_valid_upper_composite_plan()
        real_ids = [
            '11111111-1111-4111-8111-111111111111',  # intentionally unknown
        ]
        # Include both namedImage and legacyTile (e.g. Smith Bench Press 8C2B39A3-...) from real ExerciseArtworkCatalog.json
        valid_entries = ['8C2B39A3-8F47-413E-BC5F-93EC3CB313DA'] + [
            e['exerciseID'] for e in real_catalog['entries']
            if e.get('artworkID') in real_catalog['artworks'] and e['exerciseID'].upper() != '8C2B39A3-8F47-413E-BC5F-93EC3CB313DA'
        ][:7]
        self.assertEqual(len(valid_entries), 8)
        for ex, real_id in zip(plan['sessions'][0]['exercises'], valid_entries):
            ex['catalogExerciseID'] = real_id

        ok = coach_plan.validate(plan, self.preferences, require_sequence=True, catalog_data=real_catalog)
        self.assertEqual(ok['status'], 'PASS_STRUCTURE_ONLY', ok['errors'])
        self.assertEqual(ok['catalogAudit']['status'], 'PASS')
        self.assertEqual(ok['catalogAudit']['checkedExercises'], 8)

        bad_uuid = copy.deepcopy(plan)
        bad_uuid['sessions'][0]['exercises'][1]['catalogExerciseID'] = real_ids[0]
        res_bad = coach_plan.validate(bad_uuid, self.preferences, require_sequence=True, catalog_data=real_catalog)
        self.assertEqual(res_bad['status'], 'FAIL')
        self.assertTrue(any('未登记在动作配图目录' in err for err in res_bad['errors']))

        # Broken artwork mapping is also rejected
        broken_cat = copy.deepcopy(real_catalog)
        target_id = valid_entries[1].upper()
        for entry in broken_cat['entries']:
            if entry['exerciseID'].upper() == target_id:
                entry['artworkID'] = 'non-existent-artwork-key'
        res_broken = coach_plan.validate(plan, self.preferences, require_sequence=True, catalog_data=broken_cat)
        self.assertEqual(res_broken['status'], 'FAIL')
        self.assertTrue(any('缺少有效离线配图映射' in err for err in res_broken['errors']))

    def test_applied_load_delta_note_requires_real_first_set_change_or_override_reason(self):
        plan = self.make_valid_upper_composite_plan()
        bench_id = plan['sessions'][0]['exercises'][1]['catalogExerciseID']
        # First set planned weight is 20.0; baseline is 20.0; note asks to add 2.5kg
        bundle_ctx = {
            'notesContext': {
                'pendingNotes': [
                    {
                        'noteKey': 'exercise:SE-BENCH-LOAD',
                        'scope': 'exercise',
                        'trainingLocalDay': '2026-11-30',
                        'exerciseID': bench_id,
                        'exerciseName': '史密斯平卧推',
                        'noteText': '下次起始量可以加2.5kg',
                    }
                ]
            },
            'baselinesContext': {
                'exercises': [
                    {
                        'exerciseID': bench_id,
                        'latestWorkingSets': [{'setNumber': 1, 'weight': 20.0, 'reps': 14}],
                    }
                ]
            },
        }
        plan['noteResponses'] = [
            {
                'noteKey': 'exercise:SE-BENCH-LOAD',
                'originalNote': '下次起始量可以加2.5kg',
                'disposition': 'applied',
                'actionSummary': '已按备注提高首组重量',
            }
        ]

        # Forgot to bump planned weight (still 20.0 <= 20.0) -> FAIL
        res_forgot = coach_plan.validate(
            plan, self.preferences, notes_context=bundle_ctx, baselines_context=bundle_ctx, require_sequence=True
        )
        self.assertEqual(res_forgot['status'], 'FAIL')
        self.assertTrue(any('未高于基线' in err for err in res_forgot['errors']))

        # Actually bumped first set to 22.5 -> PASS
        bumped = copy.deepcopy(plan)
        bumped['sessions'][0]['exercises'][1]['plannedSets'][0]['weight'] = 22.5
        res_bumped = coach_plan.validate(
            bumped, self.preferences, notes_context=bundle_ctx, baselines_context=bundle_ctx, require_sequence=True
        )
        self.assertEqual(res_bumped['status'], 'PASS_STRUCTURE_ONLY', res_bumped['errors'])
        self.assertEqual(res_bumped['noteAudit']['loadDeltaChecks'], 1)

        # Kept weight 20.0 WITH explicit overrideReason -> PASS
        overridden = copy.deepcopy(plan)
        overridden['noteResponses'][0]['overrideReason'] = '右肩前侧微紧，本课条件守重20kg'
        res_override = coach_plan.validate(
            overridden, self.preferences, notes_context=bundle_ctx, baselines_context=bundle_ctx, require_sequence=True
        )
        self.assertEqual(res_override['status'], 'PASS_STRUCTURE_ONLY', res_override['errors'])


if __name__ == '__main__':
    unittest.main()
