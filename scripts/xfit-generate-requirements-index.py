#!/usr/bin/env python3
"""Generate a clean, searchable index of all requirements under docs/requirements/."""
import argparse
from collections import Counter
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent.parent
REQ_DIR = ROOT / "docs/requirements"
OUT_PATH = REQ_DIR / "INDEX.md"

STATUS_ORDER = ["开发中", "已确认", "真机待验收", "本地已验证", "待确认", "已验收", "已取消", "未标明"]


def parse_requirement(path: Path, req_dir: Path = REQ_DIR) -> dict:
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    title = path.stem
    for line in lines[:5]:
        if line.startswith("# "):
            title = line[2:].strip()
            if title.startswith("需求："):
                title = title[3:].strip()
            break

    def extract(label: str) -> str:
        pat = re.compile(rf"^-\s*{re.escape(label)}[：:]\s*(.+)$")
        for line in lines[:30]:
            m = pat.match(line.strip())
            if m:
                return m.group(1).strip().strip("`")
        return ""

    req_id = extract("需求 ID") or extract("需求ID") or path.stem
    status = extract("状态") or "未标明"
    # Strip trailing parenthetical explanations and markdown formatting
    status = re.split(r"[（(]", status, maxsplit=1)[0].strip().strip("`*")
    for known in STATUS_ORDER[:-1]:
        if status.startswith(known):
            status = known
            break
    if not status:
        status = "未标明"
    day = path.parent.name
    rel = path.relative_to(req_dir).as_posix()
    return {
        "day": day,
        "id": req_id,
        "title": title,
        "status": status,
        "rel": rel,
    }


def generate_index(req_dir: Path = REQ_DIR, out_path: Path = OUT_PATH) -> dict:
    items = []
    for day_dir in sorted(req_dir.iterdir(), reverse=True):
        if not day_dir.is_dir() or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", day_dir.name):
            continue
        for md in sorted(day_dir.glob("*.md"), reverse=True):
            items.append(parse_requirement(md, req_dir))

    counts = Counter(item["status"] for item in items)
    active_statuses = {"开发中", "已确认", "真机待验收", "本地已验证", "待确认"}
    active = [i for i in items if i["status"] in active_statuses]

    lines = [
        "# X-Fit / PeakEra 需求总索引",
        "",
        "本文件由 [`scripts/xfit-generate-requirements-index.py`](../../scripts/xfit-generate-requirements-index.py) 自动生成，用于快速检索全部正式需求档案；具体内容与最新验证证据以各需求原文为准。",
        "",
        f"- **总计需求**：{len(items)} 份",
        "- **状态分布**：" + " · ".join(
            f"{st} `{counts[st]}`" for st in STATUS_ORDER if counts[st]
        ) + (
            (" · " + " · ".join(f"{k} `{v}`" for k, v in counts.items() if k not in STATUS_ORDER))
            if any(k not in STATUS_ORDER for k in counts) else ""
        ),
        "",
        "## 近期与未闭环需求（最新 30 条活跃/待验收项）",
        "",
        "| 日期 | 需求 ID | 标题 | 状态 |",
        "|---|---|---|---|",
    ]
    for item in active[:30]:
        lines.append(f"| {item['day']} | `{item['id']}` | [{item['title']}]({item['rel']}) | {item['status']} |")

    lines.extend([
        "",
        "## 全量需求按月份归档",
        "",
    ])
    by_month = {}
    for item in items:
        by_month.setdefault(item["day"][:7], []).append(item)

    for month in sorted(by_month.keys(), reverse=True):
        m_items = by_month[month]
        lines.append(f"### {month}（{len(m_items)} 份）")
        lines.append("")
        lines.append("| 日期 | 需求 ID | 标题 | 状态 |")
        lines.append("|---|---|---|---|")
        for item in m_items:
            lines.append(f"| {item['day']} | `{item['id']}` | [{item['title']}]({item['rel']}) | {item['status']} |")
        lines.append("")

    out_path.write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8")
    return {"total": len(items), "active": len(active), "output": str(out_path)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--req-dir", type=Path, default=REQ_DIR)
    parser.add_argument("--output", type=Path, default=OUT_PATH)
    args = parser.parse_args()
    result = generate_index(args.req_dir, args.output)
    print(f"Generated {result['output']} ({result['total']} requirements, {result['active']} active/pending)")


if __name__ == "__main__":
    main()
