import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SKILL_DIR = Path.home() / ".codex/skills/xfit-training-coach"
SNAPSHOT_CARD = ROOT / "docs/training/当前生效编排速查卡.md"
ACTIVE_CONSTRAINTS = ROOT / "docs/training/active-constraints.json"


class CoachSkillStructureTests(unittest.TestCase):
    def test_active_snapshot_card_and_json_constraints_stay_compact_and_valid(self):
        self.assertTrue(SNAPSHOT_CARD.exists())
        card_bytes = SNAPSHOT_CARD.read_bytes()
        self.assertLessEqual(len(card_bytes), 4096, f"速查卡超出 4KB 上限：{len(card_bytes)} B")

        data = json.loads(ACTIVE_CONSTRAINTS.read_text(encoding="utf-8"))
        self.assertIn("snapshotVersion", data)
        self.assertEqual(data["planningWorkflow"]["primaryContextBundler"], "scripts/xfit-coach-context.py")
        self.assertIn("--check-catalog", data["planningWorkflow"]["requiredValidatorFlags"])

    def test_skill_progressive_disclosure_links_size_and_eval_cases(self):
        if not SKILL_DIR.exists():
            self.skipTest("local xfit-training-coach skill directory not present")

        skill_md = SKILL_DIR / "SKILL.md"
        raw = skill_md.read_bytes()
        self.assertLessEqual(len(raw), 5120, f"主 SKILL.md 超出 5KB 上限：{len(raw)} B")

        text = raw.decode("utf-8")
        self.assertIn("不适用于", text)
        self.assertIn("scripts/xfit-coach-context.py", text)
        self.assertIn("--stage skeleton", text)
        self.assertIn("--check-catalog", text)

        ref_links = re.findall(r"\]\((references/[^)]+\.md)\)", text)
        self.assertGreaterEqual(len(ref_links), 4)
        for rel in ref_links:
            target = SKILL_DIR / rel
            self.assertTrue(target.exists(), f"断链参考文档：{rel}")
            self.assertGreater(target.stat().st_size, 200)

        openai_yaml = (SKILL_DIR / "agents/openai.yaml").read_text(encoding="utf-8")
        self.assertIn("xfit-coach-context.py", openai_yaml)

        eval_path = SKILL_DIR / "evals/trigger-eval-cases.json"
        self.assertTrue(eval_path.exists())
        eval_data = json.loads(eval_path.read_text(encoding="utf-8"))
        cases = eval_data.get("cases", [])
        ids = [c["id"] for c in cases]
        self.assertEqual(len(ids), len(set(ids)), "eval case IDs must be unique")
        positives = [c for c in cases if c["shouldTrigger"] is True]
        negatives = [c for c in cases if c["shouldTrigger"] is False]
        self.assertGreaterEqual(len(positives), 10)
        self.assertGreaterEqual(len(negatives), 10)
        self.assertEqual({c["expectedRoute"] for c in positives}, {"plan", "review", "travel", "sync"})
        self.assertTrue(all(c["expectedRoute"] is None for c in negatives))


if __name__ == "__main__":
    unittest.main()
