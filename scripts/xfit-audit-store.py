#!/usr/bin/env python3
"""WAL-safe SwiftData store auditor and conservation comparator for X-Fit / PeakEra.

Replaces fragile ad-hoc SQLite queries with deterministic full-table checks:
- Copies .store plus -wal/-shm sidecars to a temp dir so WAL frames are read cleanly
  without mutating the original backup snapshot.
- Discovers all SwiftData entity tables using strict regex ^Z[A-Z0-9]+$ (avoiding
  unescaped SQLite LIKE '_' wildcard bugs that can silently match zero tables).
- Enforces minimum entity-table floor (default 25) and all 9 required core tables.
- Verifies zero row decrease across ALL entity tables, zero missing original hex(ZID)
  identifiers across the 9 core tables, and byte-identical MealPhotos durability.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import sqlite3
import sys
import tempfile
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

ENTITY_TABLE_RE = re.compile(r"^Z[A-Z0-9]+$")
PHOTO_SUFFIXES = (".jpg", ".jpeg", ".png", ".heic")
CORE_TABLES: Tuple[str, ...] = (
    "ZBODYMEASUREMENT",
    "ZJUMPROPEENTRY",
    "ZMEALENTRY",
    "ZSCHEDULEDWORKOUT",
    "ZSESSIONEXERCISE",
    "ZSETLOG",
    "ZTRAININGPREFERENCEREVISION",
    "ZTRAININGPROGRAMREVISION",
    "ZWORKOUTSESSION",
)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def find_store_file(source_dir: Path) -> Path:
    if not source_dir.is_dir():
        raise FileNotFoundError(f"数据目录不存在：{source_dir}")
    stores = sorted(p for p in source_dir.rglob("*.store") if p.is_file())
    if not stores:
        raise FileNotFoundError(f"未找到 SwiftData .store：{source_dir}")
    for p in stores:
        if p.name == "default.store":
            return p
    return stores[0]


def collect_durable_photos(source_dir: Path) -> Dict[str, str]:
    photos: Dict[str, str] = {}
    meal_dirs = sorted(p for p in source_dir.rglob("MealPhotos") if p.is_dir())
    if meal_dirs:
        roots: Sequence[Path] = meal_dirs
    else:
        roots = [source_dir]
    for root in roots:
        for p in sorted(root.rglob("*")):
            if p.is_file() and p.suffix.lower() in PHOTO_SUFFIXES:
                rel = p.relative_to(source_dir).as_posix()
                photos[rel] = sha256_file(p)
    return photos


def audit_store(source_dir: Path, audit_dir: Path, min_tables: int = 25) -> Dict[str, object]:
    if min_tables < len(CORE_TABLES):
        raise ValueError(f"min_tables ({min_tables}) 不能小于核心表数量 ({len(CORE_TABLES)})")

    store_file = find_store_file(source_dir)
    audit_dir.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="xfit-store-audit-") as tmp:
        tmp_path = Path(tmp)
        copied_store = tmp_path / store_file.name
        shutil.copy2(store_file, copied_store)
        for suffix in ("-wal", "-shm"):
            sidecar = store_file.with_name(store_file.name + suffix)
            if sidecar.is_file():
                shutil.copy2(sidecar, tmp_path / sidecar.name)

        conn = sqlite3.connect(str(copied_store))
        try:
            cur = conn.cursor()
            qc_rows = cur.execute("PRAGMA quick_check;").fetchall()
            quick_check = "\n".join(str(r[0]) for r in qc_rows).strip()
            (audit_dir / "quick-check.txt").write_text(quick_check + "\n", encoding="utf-8")
            if quick_check != "ok":
                raise RuntimeError(f"SQLite quick_check 未通过：{quick_check}")

            raw_tables = [
                str(r[0])
                for r in cur.execute(
                    "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name;"
                ).fetchall()
            ]
            entity_tables = sorted(t for t in raw_tables if ENTITY_TABLE_RE.match(t))
            if len(entity_tables) < min_tables:
                raise RuntimeError(
                    f"业务数据表数量不足：期望至少 {min_tables} 张，实际仅发现 {len(entity_tables)} 张"
                )

            missing_core = [t for t in CORE_TABLES if t not in entity_tables]
            if missing_core:
                raise RuntimeError(f"核心数据表缺失：{', '.join(missing_core)}")

            all_counts: Dict[str, int] = {}
            for table in entity_tables:
                count = int(cur.execute(f'SELECT COUNT(*) FROM "{table}";').fetchone()[0])
                all_counts[table] = count

            core_counts: Dict[str, int] = {}
            for table in CORE_TABLES:
                core_counts[table] = all_counts[table]
                ids = [
                    str(r[0]) if r[0] is not None else ""
                    for r in cur.execute(
                        f'SELECT hex(ZID) FROM "{table}" ORDER BY hex(ZID);'
                    ).fetchall()
                ]
                (audit_dir / f"{table}-ids.txt").write_text(
                    ("\n".join(ids) + "\n") if ids else "",
                    encoding="utf-8",
                )
        finally:
            conn.close()

    (audit_dir / "core-counts.tsv").write_text(
        "".join(f"{t}\t{core_counts[t]}\n" for t in CORE_TABLES),
        encoding="utf-8",
    )
    (audit_dir / "all-counts.tsv").write_text(
        "".join(f"{t}\t{all_counts[t]}\n" for t in entity_tables),
        encoding="utf-8",
    )

    file_hashes: List[str] = []
    for p in sorted(p for p in source_dir.rglob("*") if p.is_file()):
        file_hashes.append(f"{sha256_file(p)}  {p}\n")
    (audit_dir / "files.sha256").write_text("".join(file_hashes), encoding="utf-8")

    photos = collect_durable_photos(source_dir)
    (audit_dir / "photos.json").write_text(
        json.dumps(photos, indent=2, sort_keys=True, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    summary = {
        "store_relative_path": store_file.relative_to(source_dir).as_posix(),
        "quick_check": quick_check,
        "entity_table_count": len(entity_tables),
        "total_entity_rows": sum(all_counts.values()),
        "core_table_count": len(CORE_TABLES),
        "core_counts": core_counts,
        "all_counts": all_counts,
        "photo_count": len(photos),
        "photos": photos,
    }
    (audit_dir / "all-tables.json").write_text(
        json.dumps(summary, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    return summary


def _load_required_json(path: Path) -> Dict[str, object]:
    if not path.is_file():
        raise FileNotFoundError(f"缺少必需的审计结果文件：{path}")
    return json.loads(path.read_text(encoding="utf-8"))


def _load_ids(path: Path) -> List[str]:
    if not path.is_file():
        raise FileNotFoundError(f"缺少核心表 ID 审计文件：{path}")
    return [line.strip() for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def compare_audits(
    before_audit_dir: Path,
    after_audit_dir: Path,
    output_txt: Path,
    output_json: Path,
    min_tables: int = 25,
) -> Dict[str, object]:
    before = _load_required_json(before_audit_dir / "all-tables.json")
    after = _load_required_json(after_audit_dir / "all-tables.json")

    errors: List[str] = []
    if before.get("quick_check") != "ok":
        errors.append(f"安装前 quick_check 异常：{before.get('quick_check')}")
    if after.get("quick_check") != "ok":
        errors.append(f"安装后 quick_check 异常：{after.get('quick_check')}")

    before_counts: Dict[str, int] = {k: int(v) for k, v in dict(before.get("all_counts", {})).items()}
    after_counts: Dict[str, int] = {k: int(v) for k, v in dict(after.get("all_counts", {})).items()}

    if len(before_counts) < min_tables:
        errors.append(f"安装前业务表数量不足：{len(before_counts)} < {min_tables}")
    if len(after_counts) < min_tables:
        errors.append(f"安装后业务表数量不足：{len(after_counts)} < {min_tables}")

    lines: List[str] = []
    table_diffs: Dict[str, Dict[str, object]] = {}
    for table in sorted(before_counts):
        b_cnt = before_counts[table]
        if table not in after_counts:
            errors.append(f"{table} missing after comparison")
            table_diffs[table] = {"before": b_cnt, "after": None}
            lines.append(f"{table}\t{b_cnt}\tMISSING\n")
            continue
        a_cnt = after_counts[table]
        lines.append(f"{table}\t{b_cnt}\t{a_cnt}\n")
        if a_cnt != b_cnt:
            table_diffs[table] = {"before": b_cnt, "after": a_cnt}
        if a_cnt < b_cnt:
            errors.append(f"{table} decreased: {b_cnt} -> {a_cnt}")

    missing_core_ids: Dict[str, List[str]] = {}
    for table in CORE_TABLES:
        if table not in before_counts or table not in after_counts:
            errors.append(f"核心表缺失：{table}")
            continue
        b_ids = set(_load_ids(before_audit_dir / f"{table}-ids.txt"))
        a_ids = set(_load_ids(after_audit_dir / f"{table}-ids.txt"))
        missing = sorted(b_ids - a_ids)
        if missing:
            missing_core_ids[table] = missing
            errors.append(f"{table} has {len(missing)} missing original identifier(s)")

    before_photos: Dict[str, str] = dict(before.get("photos", {}))
    after_photos: Dict[str, str] = dict(after.get("photos", {}))
    photo_mismatches: List[str] = []
    for rel, b_hash in sorted(before_photos.items()):
        a_hash = after_photos.get(rel)
        if a_hash is None:
            photo_mismatches.append(f"missing:{rel}")
            errors.append(f"Meal photo missing after comparison: {rel}")
        elif a_hash != b_hash:
            photo_mismatches.append(f"changed:{rel}")
            errors.append(f"Meal photo changed after comparison: {rel}")

    conserved = len(errors) == 0
    result = {
        "conserved": conserved,
        "quick_check_before": before.get("quick_check"),
        "quick_check_after": after.get("quick_check"),
        "entity_tables_before": len(before_counts),
        "entity_tables_after": len(after_counts),
        "total_rows_before": sum(before_counts.values()),
        "total_rows_after": sum(after_counts.values()),
        "table_diffs": table_diffs,
        "missing_core_ids": missing_core_ids,
        "photos_before": len(before_photos),
        "photos_after": len(after_photos),
        "photo_mismatches": photo_mismatches,
        "errors": errors,
    }

    output_txt.parent.mkdir(parents=True, exist_ok=True)
    output_txt.write_text("".join(lines), encoding="utf-8")
    output_json.parent.mkdir(parents=True, exist_ok=True)
    output_json.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    if not conserved:
        raise RuntimeError("; ".join(errors))
    return result


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="WAL-safe SwiftData store auditor & comparator")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_audit = sub.add_parser("audit", help="Audit a backed-up App Group directory")
    p_audit.add_argument("source_dir", type=Path)
    p_audit.add_argument("audit_dir", type=Path)
    p_audit.add_argument("--min-tables", type=int, default=25)

    p_cmp = sub.add_parser("compare", help="Compare before/after audit directories")
    p_cmp.add_argument("before_audit_dir", type=Path)
    p_cmp.add_argument("after_audit_dir", type=Path)
    p_cmp.add_argument("output_txt", type=Path)
    p_cmp.add_argument("output_json", type=Path)
    p_cmp.add_argument("--min-tables", type=int, default=25)

    args = parser.parse_args(argv)
    try:
        if args.cmd == "audit":
            summary = audit_store(args.source_dir, args.audit_dir, min_tables=args.min_tables)
            print(
                f"AUDIT OK: quick_check={summary['quick_check']} "
                f"tables={summary['entity_table_count']} "
                f"rows={summary['total_entity_rows']} "
                f"photos={summary['photo_count']}"
            )
        else:
            res = compare_audits(
                args.before_audit_dir,
                args.after_audit_dir,
                args.output_txt,
                args.output_json,
                min_tables=args.min_tables,
            )
            print(
                f"COMPARE OK: tables={res['entity_tables_before']}->{res['entity_tables_after']} "
                f"rows={res['total_rows_before']}->{res['total_rows_after']} "
                f"photos={res['photos_before']}->{res['photos_after']}"
            )
        return 0
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
