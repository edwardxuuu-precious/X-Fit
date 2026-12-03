#!/usr/bin/env python3
"""Build and validate UPPER-20261130-R3 review.json and ConfirmedDailyTrainingPlanPacket JSONs."""
import hashlib
import json
from pathlib import Path
import sqlite3
import subprocess
import sys
import uuid

ROOT = Path("/Users/edward/Documents/ChatGPT/Fitness App")
OUT = ROOT / "outputs/training-plan/2026-11-30-upper-week/shoulder-r3"
NS = uuid.UUID("9c8c5e3a-2026-4d01-a8f3-120200000003")
CONFIRMED_AT = "2026-12-01T12:07:56Z"  # 2026-12-01 20:07:56 +0800
PRE_STORE = Path("/Users/edward/Library/Application Support/XFit/DeviceBackups/20261201-shoulder-r3-sync/pre-r3/phone-application-support/default.store")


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


def main():
    plan_md_path = OUT / "plan-r3.md"
    source_md = plan_md_path.read_text(encoding="utf-8")
    source_sha = sha256_bytes(source_md.encode("utf-8"))
    conf_ref = (
        f"本人于2026-12-01 20:07明确确认方案1、均衡版与本周肩部加练及有氧顺延；"
        f"REQ-20261201-204729；{source_sha}"
    )

    shoulder_exercises_spec = [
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
            "task": "肩前/中束垂直推举重点复合主项（与周五坐姿哑铃肩推器械与轨迹错开）",
            "evidenceNote": "2026-11-02 每侧片重 10×14/15×12/17.5×10/20×8（good），2026-11-06 每侧 15×14×4（good）",
            "loadGuidance": "史密斯每侧加片 10/12.5/15/17.5 kg（不含空载；状态极好第4组可试20×8）。",
            "notes": "肩前/中束复合主项。准备：空载×6→每侧5×5。距周五哑铃肩推48小时，末组优先守17.5重控质不冲力竭；若前束发紧可一对一改器械肩推中低档校准。",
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
            "task": "肩中束固定轨迹主项（支撑躯干防借力，与周五站姿哑铃侧平举互补）",
            "evidenceNote": "2026-11-02 同机完成原机显示 35×10×4（good）",
            "loadGuidance": "原机显示 30/35/35/35 kg（若同机无30档则4组守35×10–12）。",
            "notes": "肩中束固定轨迹。轻档×6准备；沉肩贴背、肘略高于腕，不耸肩代偿。",
            "sets": [
                (30.0, 14, 14, "unknown", "bilateral", 75, 90, "原机显示 30 kg（无30档改35×12）"),
                (35.0, 12, 12, "unknown", "bilateral", 75, 90, "原机显示 35 kg"),
                (35.0, 10, 12, "unknown", "bilateral", 75, 90, "原机显示 35 kg"),
                (35.0, 10, 12, "unknown", "bilateral", 75, 90, "原机显示 35 kg"),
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
            "task": "肩中束低位恒张力（补足哑铃底端张力不足，每侧独立完成）",
            "evidenceNote": "历史多条同动作单侧 3.75–5.0 kg × 10–15；本人笔记：站姿与滑杆成45°向斜后方拉感受较强",
            "loadGuidance": "单侧原机显示 3.75/5/5/5 kg，每侧分别完成（左右算1轮）。",
            "notes": "轻档每侧×5试做；沿用本人站姿与滑杆成45°向斜后方拉做法。若该龙门架最小档不同，从2.5–3.75校准起点。",
            "sets": [
                (3.75, 14, 16, "single", "single", 60, 75, "单侧 3.75 kg，左右完成算1轮"),
                (5.0, 12, 14, "single", "single", 60, 75, "单侧 5 kg，左右完成算1轮"),
                (5.0, 12, 14, "single", "single", 60, 75, "单侧 5 kg，左右完成算1轮"),
                (5.0, 10, 12, "single", "single", 60, 75, "单侧 5 kg，左右完成算1轮"),
            ],
            "timeEstimate": {"setSeconds": 100, "includesBothSides": True, "warmupSeconds": 60, "transitionSeconds": 90},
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
            "task": "肩前束单关节恒张力孤立（不额外消耗三头，保护周五推举表现）",
            "evidenceNote": "2026-10-19 同身份龙门架完成 5.0×10×4",
            "loadGuidance": "单侧原机显示 3.75/5/5/5 kg，每侧分别完成（左右算1轮）。",
            "notes": "轻档每侧×5试做；控制上举到肩高停顿，不借腰摆动。若前束已明显疲劳或肩前侧不适，优先减组或省去此项。",
            "sets": [
                (3.75, 14, 14, "single", "single", 60, 75, "单侧 3.75 kg，左右完成算1轮"),
                (5.0, 12, 12, "single", "single", 60, 75, "单侧 5 kg，左右完成算1轮"),
                (5.0, 12, 12, "single", "single", 60, 75, "单侧 5 kg，左右完成算1轮"),
                (5.0, 10, 12, "single", "single", 60, 75, "单侧 5 kg，左右完成算1轮"),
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
            "task": "肩后束水平外展恒张力（与周五哑铃反向飞鸟阻力曲线互补）",
            "evidenceNote": "2026-11-02 完成 5.0×12/12/14/14（good），2026-11-06 完成 5.0×12×4（good）",
            "loadGuidance": "龙门架每侧 5.0 kg × 4 组，站姿双臂交叉水平外展。",
            "notes": "3.75×6试做；站姿双臂交叉向后外展，避免耸肩与过度夹背代偿。龙门架占用时一对一改反向蝴蝶机。",
            "sets": [
                (5.0, 14, 14, "single", "bilateral", 60, 75, "每侧 5 kg 双臂交叉"),
                (5.0, 12, 14, "single", "bilateral", 60, 75, "每侧 5 kg 双臂交叉"),
                (5.0, 12, 12, "single", "bilateral", 60, 75, "每侧 5 kg 双臂交叉"),
                (5.0, 12, 12, "single", "bilateral", 60, 75, "每侧 5 kg 双臂交叉"),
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
            "task": "肩后束＋肩袖外旋＋中下斜方收尾（平衡本周高容量卧推与推举）",
            "evidenceNote": "历史完成 21.25×12/23.75×12/26.25×12/28.75×12（good）",
            "loadGuidance": "原机总显示 21.25/23.75/26.25/26.25 kg（按插销邻近可用档微调）。",
            "notes": "15×6试做；双手持麻绳拉向眉心并做肩外旋停顿1秒，控制不后仰借力。",
            "sets": [
                (21.25, 14, 16, "bilateral", "bilateral", 60, 75, "原机显示 21.25 kg（邻近档微调）"),
                (23.75, 12, 14, "bilateral", "bilateral", 60, 75, "原机显示 23.75 kg（邻近档微调）"),
                (26.25, 12, 12, "bilateral", "bilateral", 60, 75, "原机显示 26.25 kg（邻近档微调）"),
                (26.25, 10, 12, "bilateral", "bilateral", 60, 75, "原机显示 26.25 kg（邻近档微调）"),
            ],
            "timeEstimate": {"setSeconds": 50, "warmupSeconds": 60, "transitionSeconds": 0},
        },
    ]

    shoulder_guidance = (
        "本周单周加练肩部专场（前8＋中8＋后8，6动作24组，与12/04周五全哑铃肩部0重复）。"
        "一般热身6分钟；全程顺排无需交替块，动线：史密斯机→侧平举器械→龙门架（低位单侧2项→高位双侧2项），完整估时78.33分钟（含6分钟缓冲）。"
        "常规组不设RIR，以标准动作规范完成目标次数范围为准；仅主动标记的PR测试组选填RIR。"
        "因周一至周三连练3天且48小时后周五有上肢综合，出现肩峰/肩前侧不适或后段明显借力代偿时优先减第4项前束平举或提前停组，不硬凑组数。"
    )

    # 1. Build review.json
    review_exercises = []
    packet_exercises = []
    for ex in shoulder_exercises_spec:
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

    review_json = {
        "preferenceVersion": "SESSION-PREF-20261116-02",
        "upperShoulderPreferenceVersion": "UPPER-SHOULDER-PREF-20261201-01",
        "appPreferenceRevision": "TP-20261126-11",
        "cycleVersion": "CYCLE-20261123-01",
        "methodVersion": "MANUAL-METHOD-20261201-19",
        "singleWeekException": {
            "code": "UPPER-20261130-R3",
            "reason": "本人确认12/04综合课不改、12/02单加肩部至少6动作24组、12/01单车顺延12/03且12/03椭圆机顺延12/05保本周2次有氧",
            "effectiveWindow": "2026-11-30..2026-12-06",
            "expectedFormalExercises": 6,
            "expectedWorkingSets": 24,
        },
        "noteResponses": [
            {
                "noteKey": "exercise:C0522E97-3AE6-4F9E-8811-339C60708BF0",
                "originalNote": "下次起始量可以加2.5kg",
                "disposition": "deferred",
                "actionSummary": "本次R3仅新增12/02肩部与顺延有氧，12/04综合课按本人要求不动；保留待消费于下次胸部专项顺移+2.5kg。",
            },
            {
                "noteKey": "exercise:170411C5-DC4D-444E-A552-77EADE07AC3C",
                "originalNote": "基准可+2.5",
                "disposition": "deferred",
                "actionSummary": "本次R3不涉及上斜卧推，保留待消费于下次胸部专项顺移+2.5kg。",
            },
            {
                "noteKey": "exercise:C234B774-EE1B-4A6C-A114-6BD63128066C",
                "originalNote": "不喜欢这个动作，手疼，臀髋发力不明显手就已经疼了",
                "disposition": "deferred",
                "actionSummary": "下肢避痛排除约束，本次纯肩部不涉及；后续下肢周继续排除。",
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
            }
        ],
    }
    (OUT / "review.json").write_text(json.dumps(review_json, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # 2. Build ConfirmedDailyTrainingPlanPacket files (using Build 103 active UUIDs)
    pkt_1202 = {
        "version": 1,
        "id": det_uuid("UPPER-20261130-R3-2026-12-02-shoulder"),
        "localDay": "2026-12-02",
        "timeZoneIdentifier": "Asia/Shanghai",
        "title": "肩部专项 · 24组",
        "preferenceRevisionCode": "TP-20261126-11",
        "confirmedAt": CONFIRMED_AT,
        "confirmationReference": conf_ref,
        "sourceMarkdown": source_md,
        "sourceSHA256": source_sha,
        "guidance": shoulder_guidance,
        "exercises": packet_exercises,
    }

    pkt_1203 = {
        "version": 1,
        "id": det_uuid("UPPER-20261130-R3-2026-12-03-bike"),
        "localDay": "2026-12-03",
        "timeZoneIdentifier": "Asia/Shanghai",
        "title": "单车有氧 · 30分钟",
        "preferenceRevisionCode": "TP-20261126-11",
        "confirmedAt": CONFIRMED_AT,
        "confirmationReference": conf_ref,
        "sourceMarkdown": source_md,
        "sourceSHA256": source_sha,
        "guidance": "原12/01单车有氧顺延至周四，商业健身房固定单车。低阻热身5分钟＋稳态骑行主段20分钟＋降阻缓和5分钟，总计30分钟（1800秒）。呼吸明显加快仍能说完整句子（约RPE 4–5/10），不做冲刺，为周五综合课留足恢复。",
        "exercises": [
            {
                "catalogExerciseID": "A91B4C2E-7D6F-4E81-9A30-5C1E2B4F8D11",
                "catalogName": "单车有氧",
                "equipment": "固定单车",
                "volumeUnit": "second",
                "displayName": "单车有氧",
                "loadGuidance": "总时长30分钟（1800秒）：低阻热身5分钟＋稳态骑行20分钟＋降阻缓和5分钟。",
                "notes": "商业健身房固定单车；呼吸明显加快仍能说完整句子（约RPE 4–5/10）。单车全满时一对一改椭圆机30分钟。",
                "plannedSets": [
                    {
                        "id": det_uuid("UPPER-20261130-R3-2026-12-03-bike-set-1"),
                        "weight": 0.0,
                        "reps": 1800,
                        "weightSide": "unknown",
                        "repsSide": "unknown",
                        "actualDefaultPolicyRaw": "blank",
                        "prescription": {
                            "label": "工作组1",
                            "repsLower": 1800,
                            "repsUpper": 1800,
                            "restLowerSeconds": 0,
                            "restUpperSeconds": 0,
                            "effortCue": "总计30分钟：热身5分＋稳态骑行20分＋缓和5分",
                        },
                    }
                ],
                "planPattern": "fixed",
            }
        ],
        "replacement": {
            "scheduleID": "F5CCA9BC-3EC0-54DF-84D8-D56E4AA3F916",
            "packetSHA256": "c858f10119c50607f56f053fb43b15673f395638bdbaa0ae96f115579cc53b60",
        },
    }

    pkt_1205 = {
        "version": 1,
        "id": det_uuid("UPPER-20261130-R3-2026-12-05-elliptical"),
        "localDay": "2026-12-05",
        "timeZoneIdentifier": "Asia/Shanghai",
        "title": "椭圆机 · 30分钟",
        "preferenceRevisionCode": "TP-20261126-11",
        "confirmedAt": CONFIRMED_AT,
        "confirmationReference": conf_ref,
        "sourceMarkdown": source_md,
        "sourceSHA256": source_sha,
        "guidance": "原12/03椭圆机顺延至周六（本周单周周末有氧例外，保住本周完整2次有氧）。商业健身房椭圆机，低阻慢踩热身5分钟＋稳态主段20分钟＋降阻缓和5分钟，总计30分钟（1800秒），轻扶把手、能说完整句子（约RPE 4–5/10）。",
        "exercises": [
            {
                "catalogExerciseID": "E42C8A9F-3B51-4D72-8E19-6A4F9C2D7B22",
                "catalogName": "椭圆机",
                "equipment": "椭圆机",
                "volumeUnit": "second",
                "displayName": "椭圆机",
                "loadGuidance": "总时长30分钟（1800秒）：低阻热身5分钟＋稳态主段20分钟＋降阻缓和5分钟。",
                "notes": "商业健身房椭圆机；轻扶把手不强推拉，呼吸加快仍能说完整句子（约RPE 4–5/10）。",
                "plannedSets": [
                    {
                        "id": det_uuid("UPPER-20261130-R3-2026-12-05-elliptical-set-1"),
                        "weight": 0.0,
                        "reps": 1800,
                        "weightSide": "unknown",
                        "repsSide": "unknown",
                        "actualDefaultPolicyRaw": "blank",
                        "prescription": {
                            "label": "工作组1",
                            "repsLower": 1800,
                            "repsUpper": 1800,
                            "restLowerSeconds": 0,
                            "restUpperSeconds": 0,
                            "effortCue": "总计30分钟：热身5分＋稳态主段20分＋缓和5分",
                        },
                    }
                ],
                "planPattern": "fixed",
            }
        ],
    }

    for fname, pkt in [
        ("2026-12-02-shoulder-r3-packet.json", pkt_1202),
        ("2026-12-03-bike-r3-packet.json", pkt_1203),
        ("2026-12-05-elliptical-r3-packet.json", pkt_1205),
    ]:
        (OUT / fname).write_text(json.dumps(pkt, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    manifest = {
        "revision": "UPPER-20261130-R3",
        "requirementID": "REQ-20261201-204729",
        "confirmedAt": CONFIRMED_AT,
        "sourceMarkdown": "outputs/training-plan/2026-11-30-upper-week/shoulder-r3/plan-r3.md",
        "sourceSHA256": source_sha,
        "unchangedFridayScheduleID": "F5CCA7E6-E946-52C6-959F-41004A78E0E5",
        "packets": [
            {
                "localDay": "2026-12-02",
                "id": pkt_1202["id"],
                "title": pkt_1202["title"],
                "file": "outputs/training-plan/2026-11-30-upper-week/shoulder-r3/2026-12-02-shoulder-r3-packet.json",
                "exerciseCount": 6,
                "setCount": 24,
                "replacesScheduleID": None,
            },
            {
                "localDay": "2026-12-03",
                "id": pkt_1203["id"],
                "title": pkt_1203["title"],
                "file": "outputs/training-plan/2026-11-30-upper-week/shoulder-r3/2026-12-03-bike-r3-packet.json",
                "exerciseCount": 1,
                "setCount": 1,
                "replacesScheduleID": "F5CCA9BC-3EC0-54DF-84D8-D56E4AA3F916",
            },
            {
                "localDay": "2026-12-05",
                "id": pkt_1205["id"],
                "title": pkt_1205["title"],
                "file": "outputs/training-plan/2026-11-30-upper-week/shoulder-r3/2026-12-05-elliptical-r3-packet.json",
                "exerciseCount": 1,
                "setCount": 1,
                "replacesScheduleID": None,
            },
        ],
    }
    (OUT / "packet-manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # 3. Run standard validator + R3 exception & live-catalog checks
    val_proc = subprocess.run(
        [
            "python3", str(ROOT / "scripts/xfit-validate-coach-plan.py"),
            str(OUT / "review.json"),
            "--notes-context", str(OUT / "notes-context.json"),
            "--json-output", str(OUT / "standard-validator-raw.json"),
        ],
        capture_output=True, text=True
    )
    raw_val = json.loads((OUT / "standard-validator-raw.json").read_text())

    # Verify against live Build 103 phone backup & Friday 12/04 zero overlap
    fri_pkt = json.loads((ROOT / "outputs/training-plan/2026-11-30-upper-week/naming-r2/2026-12-04-r2-packet.json").read_text())
    fri_ids = {e["catalogExerciseID"].upper() for e in fri_pkt["exercises"]}
    r3_shoulder_ids = {e["catalogExerciseID"].upper() for e in pkt_1202["exercises"]}
    overlap = sorted(fri_ids & r3_shoulder_ids)

    conn = sqlite3.connect(f"file:{PRE_STORE}?mode=ro", uri=True)
    conn.row_factory = sqlite3.Row
    cur = conn.cursor()
    catalog_checks = []
    for pkt in (pkt_1202, pkt_1203, pkt_1205):
        for ex in pkt["exercises"]:
            row = cur.execute(
                "SELECT ZNAME, ZEQUIPMENT, ZVOLUMEUNITRAW, ZISARCHIVED FROM ZEXERCISE WHERE ZID = ?",
                (uuid.UUID(ex["catalogExerciseID"]).bytes,)
            ).fetchone()
            db_unit = row["ZVOLUMEUNITRAW"] or "kilogram" if row else None
            ok = bool(row and row["ZISARCHIVED"] == 0 and row["ZNAME"] == ex["catalogName"]
                      and row["ZEQUIPMENT"] == ex["equipment"] and db_unit == ex["volumeUnit"])
            catalog_checks.append({
                "localDay": pkt["localDay"],
                "catalogExerciseID": ex["catalogExerciseID"],
                "catalogName": ex["catalogName"],
                "equipment": ex["equipment"],
                "volumeUnit": ex["volumeUnit"],
                "liveBuild103Match": ok,
            })

    # Verify standard validator ONLY flagged the intentional single-week 6-exercise exception
    expected_only_err = ["2026-12-02：正式动作6，应为8—8"]
    other_errors = [e for e in raw_val.get("errors", []) if e not in expected_only_err]

    r3_audit = {
        "status": "PASS_R3_SINGLE_WEEK_EXCEPTION" if (not other_errors and not overlap and all(c["liveBuild103Match"] for c in catalog_checks) and raw_val.get("noteAudit", {}).get("status") == "PASS") else "FAIL",
        "estimatedMinutes_2026_12_02": raw_val["sessions"][0]["estimatedMinutes"],
        "formalExercises_2026_12_02": raw_val["sessions"][0]["formalExercises"],
        "plannedWorkingSets_2026_12_02": raw_val["sessions"][0]["plannedGroups"]["resistance"],
        "overlapWithFridayComposite": overlap,
        "noteAudit": raw_val.get("noteAudit"),
        "expectedNormal8ExerciseDeviation": [e for e in raw_val.get("errors", []) if e in expected_only_err],
        "unexpectedValidatorErrors": other_errors,
        "liveBuild103CatalogChecks": catalog_checks,
    }
    (OUT / "validation.json").write_text(json.dumps(r3_audit, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(r3_audit, ensure_ascii=False, indent=2))
    if r3_audit["status"] != "PASS_R3_SINGLE_WEEK_EXCEPTION":
        sys.exit(1)


if __name__ == "__main__":
    main()
