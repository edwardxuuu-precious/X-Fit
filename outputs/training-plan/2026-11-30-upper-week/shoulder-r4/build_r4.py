#!/usr/bin/env python3
"""Build and validate UPPER-20261130-R4 (9 exercises / 36 sets) review.json and ConfirmedDailyTrainingPlanPacket."""
import hashlib
import json
from pathlib import Path
import sqlite3
import subprocess
import sys
import uuid

ROOT = Path("/Users/edward/Documents/ChatGPT/Fitness App")
OUT = ROOT / "outputs/training-plan/2026-11-30-upper-week/shoulder-r4"
NS = uuid.UUID("9c8c5e3a-2026-4d02-a8f4-120200000004")
CONFIRMED_AT = "2026-12-02T00:29:44Z"  # 2026-12-02 08:29:44 +0800
PRE_STORE = Path("/Users/edward/Library/Application Support/XFit/DeviceBackups/20261202-0830-shoulder-r4/pre-r4/phone-application-support/default.store")


def det_uuid(label: str) -> str:
    return str(uuid.uuid5(NS, label)).upper()


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def make_set(ex_key: str, idx: int, weight: float, reps_low: int, reps_high: int,
             w_side: str, r_side: str, rest_low: int, rest_high: int, cue: str):
    return {
        "id": det_uuid(f"{ex_key}-set-{idx}"),
        "weight": float(weight),
        "reps": int(reps_low),
        "weightSide": w_side,
        "repsSide": r_side,
        "actualDefaultPolicyRaw": "blank",
        "prescription": {
            "label": f"工作组{idx}",
            "repsLower": int(reps_low),
            "repsUpper": int(reps_high),
            "restLowerSeconds": int(rest_low),
            "restUpperSeconds": int(rest_high),
            "effortCue": cue,
        },
    }


def make_alternating_block(ex_a_id: str, a_set_s: int, a_rest_low: int,
                           ex_b_id: str, b_set_s: int, b_rest_low: int, gap: int = 10):
    events = []
    a_ends, b_ends = [], []
    for i in range(4):
        a_start = 0 if i == 0 else max(b_ends[-1] + gap, a_ends[-1] + a_rest_low)
        a_end = a_start + a_set_s
        events.append({"exerciseID": ex_a_id, "setIndex": i, "startSeconds": a_start})
        a_ends.append(a_end)

        b_start = a_end + gap if i == 0 else max(a_end + gap, b_ends[-1] + b_rest_low)
        b_end = b_start + b_set_s
        events.append({"exerciseID": ex_b_id, "setIndex": i, "startSeconds": b_start})
        b_ends.append(b_end)
    return {"exerciseIDs": [ex_a_id, ex_b_id], "events": events}


def main():
    plan_md_path = OUT / "plan-r4.md"
    source_md = plan_md_path.read_text(encoding="utf-8")
    source_sha = sha256_bytes(source_md.encode("utf-8"))
    conf_ref = (
        f"本人于2026-12-02 08:29明确确认「确认这份动作今天采用这个」：本日单日拓展9动作36组（UPPER-20261130-R4）；"
        f"REQ-20261202-083017；{source_sha}"
    )

    exercises_spec = [
        {
            "key": "smith-press",
            "catalogExerciseID": "57E855E6-E0AB-46FB-AE88-AED4ABF9144B",
            "catalogName": "Smith shoulder press",
            "displayName": "Smith shoulder press",
            "equipment": "史密斯机",
            "volumeUnit": "kilogram",
            "category": "resistance",
            "primaryTarget": True,
            "priority": True,
            "loadRole": "heavy",
            "planPattern": "pyramidUp",
            "task": "肩前/中束垂直推举重点复合主项（独立完成，与周五坐姿哑铃肩推器械轨迹错开）",
            "evidenceNote": "2026-11-02 每侧片重 10×14/15×12/17.5×10/20×8（good），2026-11-06 每侧 15×14×4（good）",
            "loadGuidance": "史密斯每侧加片 10/12.5/15/17.5 kg（不含空载；状态极好第4组可试20×8）。",
            "notes": "独立完成。肩前/中束复合主项；准备：空载×6→每侧5×5。距周五哑铃肩推48小时，末组先守17.5重控质不冲力竭；若前束发紧一对一改器械肩推中低档校准。",
            "sets": [
                (10.0, 14, 14, "single", "bilateral", 120, 120, "每侧加片 10 kg"),
                (12.5, 12, 12, "single", "bilateral", 120, 120, "每侧加片 12.5 kg"),
                (15.0, 10, 10, "single", "bilateral", 120, 120, "每侧加片 15 kg"),
                (17.5, 8, 8, "single", "bilateral", 120, 120, "每侧加片 17.5 kg（状态极好可试20×8）"),
            ],
            "timeEstimate": {"setSeconds": 50, "warmupSeconds": 120, "transitionSeconds": 90},
        },
        {
            "key": "machine-lat-raise",
            "catalogExerciseID": "9BB12534-10A3-435D-BE9A-10A70ED0616F",
            "catalogName": "器械坐姿侧平举",
            "displayName": "器械坐姿侧平举",
            "equipment": "器械",
            "volumeUnit": "kilogram",
            "category": "resistance",
            "primaryTarget": True,
            "priority": False,
            "loadRole": "moderate",
            "planPattern": "fixed",
            "task": "肩中束固定轨迹主项（独立完成，与周五站姿哑铃侧平举互补）",
            "evidenceNote": "2026-11-02 同机完成原机显示 35×10×4（good）",
            "loadGuidance": "原机显示 30/35/35/35 kg（若同机无30档则4组守35×10–12）。",
            "notes": "独立完成。肩中束固定轨迹；轻档×6准备；沉肩贴背、肘略高于腕，不耸肩代偿。",
            "sets": [
                (30.0, 14, 14, "unknown", "bilateral", 75, 90, "原机显示 30 kg（无30档改35×12）"),
                (35.0, 12, 12, "unknown", "bilateral", 75, 90, "原机显示 35 kg"),
                (35.0, 10, 12, "unknown", "bilateral", 75, 90, "原机显示 35 kg"),
                (35.0, 10, 12, "unknown", "bilateral", 75, 90, "原机显示 35 kg"),
            ],
            "timeEstimate": {"setSeconds": 50, "warmupSeconds": 60, "transitionSeconds": 90},
        },
        {
            "key": "reverse-pec-deck",
            "catalogExerciseID": "FE385368-CC8C-49A5-A4A5-C65978C5B6B8",
            "catalogName": "反向蝴蝶机",
            "displayName": "反向蝴蝶机",
            "equipment": "器械",
            "volumeUnit": "kilogram",
            "category": "resistance",
            "primaryTarget": True,
            "priority": False,
            "loadRole": "moderate",
            "planPattern": "fixed",
            "task": "肩后束固定轨迹水平外展（独立完成，补足后链肩带且保护周五推举）",
            "evidenceNote": "本UUID无近期记录；参考2026-09-11同类器械坐姿反向飞鸟15×10×4（待同机首组校准）",
            "loadGuidance": "原机显示 15/20/20/20 kg（首组校准，按同机实际档位微调一档）。",
            "notes": "独立完成。轻档×6准备；微屈肘向外打开至身体平面，沉肩不耸肩借力。",
            "sets": [
                (15.0, 14, 14, "unknown", "bilateral", 60, 75, "原机显示 15 kg（首组校准）"),
                (20.0, 12, 12, "unknown", "bilateral", 60, 75, "原机显示 20 kg（按首组微调）"),
                (20.0, 12, 12, "unknown", "bilateral", 60, 75, "原机显示 20 kg"),
                (20.0, 10, 12, "unknown", "bilateral", 60, 75, "原机显示 20 kg"),
            ],
            "timeEstimate": {"setSeconds": 50, "warmupSeconds": 60, "transitionSeconds": 90},
        },
        {
            "key": "cable-lat-raise",
            "catalogExerciseID": "FB7C64D1-B80D-44DF-834D-FBCB7B5F9F30",
            "catalogName": "绳索侧平举",
            "displayName": "绳索侧平举",
            "equipment": "龙门架",
            "volumeUnit": "kilogram",
            "category": "resistance",
            "primaryTarget": True,
            "priority": False,
            "loadRole": "light",
            "planPattern": "fixed",
            "task": "肩中束低位恒张力（块A与悬垂举腿零竞争交替4轮，每侧独立完成）",
            "evidenceNote": "历史多条同动作单侧 3.75–5.0 kg × 10–15；本人笔记：站姿与滑杆成45°向斜后方拉感受较强",
            "loadGuidance": "单侧原机显示 3.75/5/5/5 kg，每侧分别完成（左右算1轮）。",
            "notes": "块A：与悬垂举腿交替4轮（同动作实休70秒）。轻档每侧×5试做；沿用站姿与滑杆成45°向斜后方拉。滑轮档位不同时从2.5–3.75校准起点。",
            "sets": [
                (3.75, 14, 16, "single", "single", 60, 75, "单侧 3.75 kg，左右算1轮（块A实休70s）"),
                (5.0, 12, 14, "single", "single", 60, 75, "单侧 5 kg，左右算1轮（块A实休70s）"),
                (5.0, 12, 14, "single", "single", 60, 75, "单侧 5 kg，左右算1轮（块A实休70s）"),
                (5.0, 10, 12, "single", "single", 60, 75, "单侧 5 kg，左右算1轮（块A实休70s）"),
            ],
            "timeEstimate": {"setSeconds": 100, "includesBothSides": True, "warmupSeconds": 60, "transitionSeconds": 90},
        },
        {
            "key": "hanging-leg-raise",
            "catalogExerciseID": "56A219E5-1719-428A-B4BC-FE565C0A7B52",
            "catalogName": "悬垂举腿",
            "displayName": "悬垂举腿",
            "equipment": "自重",
            "volumeUnit": "count",
            "category": "core",
            "primaryTarget": False,
            "priority": False,
            "loadRole": "light",
            "planPattern": "fixed",
            "task": "核心下腹屈髋（块A与绳索侧平举零竞争交替4轮，补足本周下腹空白）",
            "evidenceNote": "2026-11-26 与 2026-11-17 同口径完成自重 15×4（good）",
            "loadGuidance": "自重计数 15/15/15/15 次。",
            "notes": "块A：与绳索侧平举交替4轮（同动作实休120秒）。自重×5准备；控骨盆后倾卷起、下放不甩腿。若握力偏累可改肘托架或一对一换绳索卷腹。",
            "sets": [
                (0.0, 15, 15, "unknown", "bilateral", 90, 120, "自重 15 次（块A实休120s）"),
                (0.0, 15, 15, "unknown", "bilateral", 90, 120, "自重 15 次（块A实休120s）"),
                (0.0, 15, 15, "unknown", "bilateral", 90, 120, "自重 15 次（块A实休120s）"),
                (0.0, 15, 15, "unknown", "bilateral", 90, 120, "自重 15 次（块A实休120s）"),
            ],
            "timeEstimate": {"setSeconds": 50, "warmupSeconds": 60, "transitionSeconds": 90},
        },
        {
            "key": "cable-front-raise",
            "catalogExerciseID": "BA327B41-55AD-49F7-BFB2-B948135635B2",
            "catalogName": "Cable shoulder Front pull",
            "displayName": "Cable shoulder Front pull",
            "equipment": "龙门架",
            "volumeUnit": "kilogram",
            "category": "resistance",
            "primaryTarget": True,
            "priority": False,
            "loadRole": "light",
            "planPattern": "fixed",
            "task": "肩前束单关节恒张力孤立（块B与绳索反向飞鸟前后束拮抗交替4轮）",
            "evidenceNote": "2026-10-19 同身份龙门架完成 5.0×10×4",
            "loadGuidance": "单侧原机显示 3.75/5/5/5 kg，每侧分别完成（左右算1轮）。",
            "notes": "块B：与绳索反向飞鸟同龙门架前后束交替4轮（同动作实休70秒）。轻档每侧×5试做；控制上举到肩高停顿，不借腰摆动。前束疲劳或不适优先减组或省去。",
            "sets": [
                (3.75, 14, 14, "single", "single", 60, 75, "单侧 3.75 kg，左右算1轮（块B实休70s）"),
                (5.0, 12, 12, "single", "single", 60, 75, "单侧 5 kg，左右算1轮（块B实休70s）"),
                (5.0, 12, 12, "single", "single", 60, 75, "单侧 5 kg，左右算1轮（块B实休70s）"),
                (5.0, 10, 12, "single", "single", 60, 75, "单侧 5 kg，左右算1轮（块B实休70s）"),
            ],
            "timeEstimate": {"setSeconds": 95, "includesBothSides": True, "warmupSeconds": 60, "transitionSeconds": 90},
        },
        {
            "key": "cable-reverse-fly",
            "catalogExerciseID": "67518BD0-1C2E-464C-8753-EB48E62581DB",
            "catalogName": "绳索反向飞鸟",
            "displayName": "绳索反向飞鸟",
            "equipment": "龙门架",
            "volumeUnit": "kilogram",
            "category": "resistance",
            "primaryTarget": True,
            "priority": False,
            "loadRole": "moderate",
            "planPattern": "fixed",
            "task": "肩后束高位交叉水平外展（块B与前平举同龙门架拮抗交替4轮）",
            "evidenceNote": "2026-11-02 完成 5.0×12/12/14/14（good），2026-11-06 完成 5.0×12×4（good）",
            "loadGuidance": "龙门架每侧 5.0 kg × 4 组，站姿双臂交叉水平外展。",
            "notes": "块B：与Cable shoulder Front pull前后束交替4轮（同动作实休115秒）。3.75×6试做；站姿双臂交叉向后外展，避免耸肩与过度夹背代偿。",
            "sets": [
                (5.0, 14, 14, "single", "bilateral", 90, 120, "每侧 5 kg 双臂交叉（块B实休115s）"),
                (5.0, 12, 14, "single", "bilateral", 90, 120, "每侧 5 kg 双臂交叉（块B实休115s）"),
                (5.0, 12, 12, "single", "bilateral", 90, 120, "每侧 5 kg 双臂交叉（块B实休115s）"),
                (5.0, 12, 12, "single", "bilateral", 90, 120, "每侧 5 kg 双臂交叉（块B实休115s）"),
            ],
            "timeEstimate": {"setSeconds": 50, "warmupSeconds": 60, "transitionSeconds": 90},
        },
        {
            "key": "cable-overhead-tricep",
            "catalogExerciseID": "7DEF3925-CD46-4959-986A-7701342C58F6",
            "catalogName": "绳索过顶臂屈伸",
            "displayName": "绳索过顶臂屈伸",
            "equipment": "龙门架",
            "volumeUnit": "kilogram",
            "category": "resistance",
            "primaryTarget": False,
            "priority": False,
            "loadRole": "light",
            "planPattern": "fixed",
            "task": "三头长头过顶拉伸位（块C与面拉同龙门架麻绳推拉拮抗交替4轮，距周一/周五三头各满48h）",
            "evidenceNote": "本UUID无完成记录；参考11/30绳索下压12.5–20×20（good），过顶力臂更长故由10kg起步首组校准",
            "loadGuidance": "原机总显示 10/12.5/12.5/12.5 kg（麻绳双手，首组校准）。",
            "notes": "块C：与面拉同龙门架麻绳推拉交替4轮（同动作实休70秒）。7.5×6试做；大臂固定耳侧、伸肘不塌腰，按首组质量微调一档。",
            "sets": [
                (10.0, 14, 14, "bilateral", "bilateral", 60, 90, "原机显示 10 kg（首组校准，块C实休70s）"),
                (12.5, 12, 12, "bilateral", "bilateral", 60, 90, "原机显示 12.5 kg（块C实休70s）"),
                (12.5, 12, 12, "bilateral", "bilateral", 60, 90, "原机显示 12.5 kg（块C实休70s）"),
                (12.5, 10, 12, "bilateral", "bilateral", 60, 90, "原机显示 12.5 kg（块C实休70s）"),
            ],
            "timeEstimate": {"setSeconds": 50, "warmupSeconds": 60, "transitionSeconds": 90},
        },
        {
            "key": "face-pull",
            "catalogExerciseID": "419F076E-F9D7-44C2-A6F0-31452FEC7F7A",
            "catalogName": "面拉",
            "displayName": "面拉",
            "equipment": "龙门架",
            "volumeUnit": "kilogram",
            "category": "resistance",
            "primaryTarget": True,
            "priority": False,
            "loadRole": "light",
            "planPattern": "pyramidUp",
            "task": "肩后束＋肩袖外旋收尾（块C与绳索过顶臂屈伸同龙门架麻绳推拉交替4轮）",
            "evidenceNote": "历史完成 21.25×12/23.75×12/26.25×12/28.75×12（good）",
            "loadGuidance": "原机总显示 21.25/23.75/26.25/26.25 kg（按插销邻近可用档微调）。",
            "notes": "块C：与绳索过顶臂屈伸推拉交替4轮（同动作实休70秒）。15×6试做；双手持麻绳拉向眉心并做肩外旋停顿1秒，不后仰借力。",
            "sets": [
                (21.25, 14, 16, "bilateral", "bilateral", 60, 90, "原机显示 21.25 kg（块C实休70s）"),
                (23.75, 12, 14, "bilateral", "bilateral", 60, 90, "原机显示 23.75 kg（块C实休70s）"),
                (26.25, 12, 12, "bilateral", "bilateral", 60, 90, "原机显示 26.25 kg（块C实休70s）"),
                (26.25, 10, 12, "bilateral", "bilateral", 60, 90, "原机显示 26.25 kg（块C实休70s）"),
            ],
            "timeEstimate": {"setSeconds": 50, "warmupSeconds": 60, "transitionSeconds": 0},
        },
    ]

    guidance = (
        "本日单日拓展方案（9动作36组：肩7［前8/中8/后12］＋三头长头1＋核心下腹1，与本周已练及12/04周五上肢综合0重复）。"
        "一般热身6分钟；前3项独立完成（史密斯机→坐姿侧平举机→反向蝴蝶机），后6项拆3组零竞争/拮抗交替块各4轮："
        "块A（绳索侧平举↔悬垂举腿，实休70s/120s）、块B（Cable shoulder Front pull↔绳索反向飞鸟，实休70s/115s）、"
        "块C（绳索过顶臂屈伸↔面拉，实休70s/70s），完整估时88.08分钟（含6分钟缓冲，≤90分钟）。"
        "常规组不设RIR，以标准动作完成目标次数区间为准；仅主动标记的PR测试组选填RIR。"
        "因连续第3天力量且48小时后周五有综合课，若出现肩峰/肩前侧不适、握力不足、代偿或无法交替接近90分钟上限，优先省去前平举或悬垂举腿末组/整项，不硬凑。"
    )

    review_exercises = []
    packet_exercises = []
    for ex in exercises_spec:
        sets = [make_set(ex["key"], i + 1, *s) for i, s in enumerate(ex["sets"])]
        review_exercises.append({
            "catalogExerciseID": ex["catalogExerciseID"],
            "displayName": ex["displayName"],
            "volumeUnit": ex["volumeUnit"],
            "category": ex["category"],
            "primaryTarget": ex["primaryTarget"],
            "priority": ex["priority"],
            "loadRole": ex["loadRole"],
            "task": ex["task"],
            "evidenceNote": ex["evidenceNote"],
            "loadGuidance": ex["loadGuidance"],
            "plannedSets": sets,
            "timeEstimate": ex["timeEstimate"],
        })
        packet_exercises.append({
            "catalogExerciseID": ex["catalogExerciseID"],
            "catalogName": ex["catalogName"],
            "equipment": ex["equipment"],
            "volumeUnit": ex["volumeUnit"],
            "displayName": ex["displayName"],
            "loadGuidance": ex["loadGuidance"],
            "notes": ex["notes"],
            "plannedSets": sets,
            "planPattern": ex["planPattern"],
        })

    execution_blocks = [
        make_alternating_block("FB7C64D1-B80D-44DF-834D-FBCB7B5F9F30", 100, 60,
                               "56A219E5-1719-428A-B4BC-FE565C0A7B52", 50, 90),
        make_alternating_block("BA327B41-55AD-49F7-BFB2-B948135635B2", 95, 60,
                               "67518BD0-1C2E-464C-8753-EB48E62581DB", 50, 90),
        make_alternating_block("7DEF3925-CD46-4959-986A-7701342C58F6", 50, 60,
                               "419F076E-F9D7-44C2-A6F0-31452FEC7F7A", 50, 60),
    ]

    review_json = {
        "preferenceVersion": "SESSION-PREF-20261116-02",
        "upperShoulderPreferenceVersion": "UPPER-SHOULDER-PREF-20261201-01",
        "appPreferenceRevision": "TP-20261126-11",
        "cycleVersion": "CYCLE-20261123-01",
        "methodVersion": "MANUAL-METHOD-20261201-19",
        "singleDayException": {
            "code": "UPPER-20261130-R4",
            "reason": "本人于2026-12-02 08:29明确要求并确认将今天肩部训练拓展至9动作36组（肩7＋三头1＋核心1），通过3组零竞争交替块严格控制在90分钟内",
            "effectiveDay": "2026-12-02",
            "expectedFormalExercises": 9,
            "expectedWorkingSets": 36,
        },
        "noteResponses": [
            {
                "noteKey": "exercise:C0522E97-3AE6-4F9E-8811-339C60708BF0",
                "originalNote": "下次起始量可以加2.5kg",
                "disposition": "deferred",
                "actionSummary": "本日R4不含平卧推，12/04综合课按本人决定不动；保留待消费于下次胸部专项顺移+2.5kg。",
            },
            {
                "noteKey": "exercise:170411C5-DC4D-444E-A552-77EADE07AC3C",
                "originalNote": "基准可+2.5",
                "disposition": "deferred",
                "actionSummary": "本日R4不含上斜卧推，保留待消费于下次胸部专项顺移+2.5kg。",
            },
            {
                "noteKey": "exercise:C234B774-EE1B-4A6C-A114-6BD63128066C",
                "originalNote": "不喜欢这个动作，手疼，臀髋发力不明显手就已经疼了",
                "disposition": "deferred",
                "actionSummary": "下肢避痛排除约束，本日不涉及；后续下肢周继续排除。",
            },
            {
                "noteKey": "exercise:4BDD3850-AE61-43BA-B59E-0E1C442E2F03",
                "originalNote": "这个动作的ui设计需要调整，有负重的应该在上面显示有重量的区域。另外输入框也太卡了",
                "disposition": "non_prescription",
                "actionSummary": "纯App界面与输入体验反馈，不修改训练处方。",
            },
        ],
        "sessions": [
            {
                "key": "2026-12-02",
                "generalWarmupSeconds": 360,
                "bufferSeconds": 360,
                "exercises": review_exercises,
                "executionBlocks": execution_blocks,
            }
        ],
    }
    (OUT / "review.json").write_text(json.dumps(review_json, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    pkt_1202 = {
        "version": 1,
        "id": det_uuid("UPPER-20261130-R4-2026-12-02-shoulder-36"),
        "localDay": "2026-12-02",
        "timeZoneIdentifier": "Asia/Shanghai",
        "title": "肩部专项＋三头＋核心 · 36组",
        "preferenceRevisionCode": "TP-20261126-11",
        "confirmedAt": CONFIRMED_AT,
        "confirmationReference": conf_ref,
        "sourceMarkdown": source_md,
        "sourceSHA256": source_sha,
        "guidance": guidance,
        "exercises": packet_exercises,
    }
    pkt_path = OUT / "2026-12-02-shoulder-r4-packet.json"
    pkt_path.write_text(json.dumps(pkt_1202, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    manifest = {
        "revision": "UPPER-20261130-R4",
        "requirementID": "REQ-20261202-083017",
        "supersedesLocalDayPlan": "REQ-20261201-204729/2026-12-02-shoulder-r3",
        "confirmedAt": CONFIRMED_AT,
        "sourceMarkdown": "outputs/training-plan/2026-11-30-upper-week/shoulder-r4/plan-r4.md",
        "sourceSHA256": source_sha,
        "unchangedFridayScheduleID": "F5CCA7E6-E946-52C6-959F-41004A78E0E5",
        "packets": [
            {
                "localDay": "2026-12-02",
                "id": pkt_1202["id"],
                "title": pkt_1202["title"],
                "file": "outputs/training-plan/2026-11-30-upper-week/shoulder-r4/2026-12-02-shoulder-r4-packet.json",
                "exerciseCount": 9,
                "setCount": 36,
                "replacesScheduleID": None,
            }
        ],
    }
    (OUT / "packet-manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # Validate via standard coach plan validator
    subprocess.run(
        [
            "python3", str(ROOT / "scripts/xfit-validate-coach-plan.py"),
            str(OUT / "review.json"),
            "--notes-context", str(OUT / "notes-context.json"),
            "--json-output", str(OUT / "standard-validator-raw.json"),
        ],
        capture_output=True, text=True
    )
    raw_val = json.loads((OUT / "standard-validator-raw.json").read_text())

    # Check zero overlap with 11/30, 12/01 completed actuals and 12/04 Friday composite
    conn = sqlite3.connect(f"file:{PRE_STORE}?mode=ro", uri=True)
    conn.row_factory = sqlite3.Row
    cur = conn.cursor()

    r4_ids = {e["catalogExerciseID"].upper() for e in pkt_1202["exercises"]}
    fri_row = cur.execute("SELECT ZPLANSNAPSHOTJSON FROM ZSCHEDULEDWORKOUT WHERE hex(ZID) = 'F5CCA7E6E94652C6959F41004A78E0E5'").fetchone()
    fri_ids = {e["exerciseID"].upper() for e in json.loads(fri_row["ZPLANSNAPSHOTJSON"])}
    week_done_ids = {
        str(uuid.UUID(bytes=r["ZEXERCISEID"])).upper()
        for r in cur.execute("""
            SELECT se.ZEXERCISEID FROM ZSESSIONEXERCISE se
            JOIN ZWORKOUTSESSION s ON se.ZSESSIONID = s.ZID
            WHERE s.ZTRAININGLOCALDAY IN ('2026-11-30', '2026-12-01') AND s.ZSTATUSRAW = 'completed'
        """).fetchall()
    }
    overlap_friday = sorted(fri_ids & r4_ids)
    overlap_week_done = sorted(week_done_ids & r4_ids)

    tech_personal = json.loads((ROOT / "FitnessApp/Resources/ExerciseTechniqueCatalog.json").read_text())["personal"]
    art_entries = json.loads((ROOT / "FitnessApp/Resources/ExerciseArtworkCatalog.json").read_text())["entries"]
    art_by_id = {e.get("id", "").upper(): e for e in art_entries if isinstance(e, dict)}
    art_by_name = {n: e for e in art_entries if isinstance(e, dict) for n in ([e.get("name", "")] + e.get("aliases", []) + e.get("names", []))}

    catalog_checks = []
    for ex in pkt_1202["exercises"]:
        row = cur.execute(
            "SELECT ZNAME, ZEQUIPMENT, ZVOLUMEUNITRAW, ZISARCHIVED FROM ZEXERCISE WHERE ZID = ?",
            (uuid.UUID(ex["catalogExerciseID"]).bytes,)
        ).fetchone()
        db_unit = row["ZVOLUMEUNITRAW"] or "kilogram" if row else None
        live_ok = bool(row and row["ZISARCHIVED"] == 0 and row["ZNAME"] == ex["catalogName"]
                       and row["ZEQUIPMENT"] == ex["equipment"] and db_unit == ex["volumeUnit"])
        uid_up = ex["catalogExerciseID"].upper()
        tech_ok = uid_up in tech_personal
        art_ok = (uid_up in art_by_id) or (ex["catalogName"] in art_by_name)
        # Swift ConfirmedDailyTrainingPlanService.validate() set-level checks
        sets_ok = all(
            s["reps"] == s["prescription"]["repsLower"]
            and s["actualDefaultPolicyRaw"] == "blank"
            and (ex["volumeUnit"] == "kilogram" or s["weight"] == 0.0)
            for s in ex["plannedSets"]
        )
        catalog_checks.append({
            "catalogExerciseID": uid_up,
            "catalogName": ex["catalogName"],
            "equipment": ex["equipment"],
            "volumeUnit": ex["volumeUnit"],
            "liveBuild105Match": live_ok,
            "techniqueCatalogMatch": tech_ok,
            "offlineArtworkMatch": art_ok,
            "swiftContractSetsMatch": sets_ok,
        })

    expected_only_err = ["2026-12-02：正式动作9，应为8—8"]
    other_errors = [e for e in raw_val.get("errors", []) if e not in expected_only_err]
    all_checks_ok = (
        not other_errors
        and not overlap_friday
        and not overlap_week_done
        and raw_val["sessions"][0]["estimatedMinutes"] <= 90.0
        and raw_val.get("noteAudit", {}).get("status") == "PASS"
        and all(
            c["liveBuild105Match"] and c["techniqueCatalogMatch"] and c["offlineArtworkMatch"] and c["swiftContractSetsMatch"]
            for c in catalog_checks
        )
    )
    audit = {
        "status": "PASS_R4_SINGLE_DAY_EXCEPTION" if all_checks_ok else "FAIL",
        "estimatedMinutes_2026_12_02": raw_val["sessions"][0]["estimatedMinutes"],
        "formalExercises_2026_12_02": raw_val["sessions"][0]["formalExercises"],
        "primaryShoulderExercises_2026_12_02": raw_val["sessions"][0]["primaryExercises"],
        "plannedGroups": raw_val["sessions"][0]["plannedGroups"],
        "executionBlocks": raw_val["sessions"][0].get("executionBlocks", []),
        "overlapWithFridayComposite": overlap_friday,
        "overlapWithMonTueCompleted": overlap_week_done,
        "noteAudit": raw_val.get("noteAudit"),
        "expectedNormal8ExerciseDeviation": [e for e in raw_val.get("errors", []) if e in expected_only_err],
        "unexpectedValidatorErrors": other_errors,
        "packetSHA256": sha256_bytes(pkt_path.read_bytes()),
        "liveBuild105CatalogChecks": catalog_checks,
    }
    (OUT / "validation.json").write_text(json.dumps(audit, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(audit, ensure_ascii=False, indent=2))
    if audit["status"] != "PASS_R4_SINGLE_DAY_EXCEPTION":
        sys.exit(1)


if __name__ == "__main__":
    main()
