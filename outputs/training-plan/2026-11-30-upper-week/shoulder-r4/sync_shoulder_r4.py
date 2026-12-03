#!/usr/bin/env python3
"""Controlled R4 sync for 2026-12-02 (preview-only or apply + idempotency + readback + full DB conservation).

Usage:
  # Read-only preflight preview on iPhone (writes ZERO SwiftData records):
  python3 sync_shoulder_r4.py --preview-only --run-tag preflight-r4

  # Full apply for 2026-12-02 after 12/03 elliptical->12/05 and 12/02 cycling->12/03 clear 12/02:
  python3 sync_shoulder_r4.py --apply --baseline-dir "<pre-apply backup dir>" --run-tag r4-final
"""
import argparse
from contextlib import closing
import hashlib
import json
from pathlib import Path
import sqlite3
import subprocess

ROOT = Path("/Users/edward/Documents/ChatGPT/Fitness App")
OUT = ROOT / "outputs/training-plan/2026-11-30-upper-week/shoulder-r4"
DEV = "00008150-001E49912122401C"
BUNDLE = "com.edward.FitnessApp"
GROUP = "group.com.edward.FitnessApp"
EXCHANGE = ROOT / "scripts/xfit-meal-exchange.py"


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run_exchange(op: str, payload: Path, output_dir: Path) -> dict:
    sha = sha256_file(payload)
    cmd = [
        "python3", str(EXCHANGE), op,
        "--device", DEV,
        "--payload", str(payload),
        "--approved-sha256", sha,
        "--output", str(output_dir),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    log_path = output_dir.parent / f"{output_dir.name}.log"
    log_path.parent.mkdir(parents=True, exist_ok=True)
    log_path.write_text(f"CMD: {' '.join(cmd)}\nEXIT: {res.returncode}\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}\n")
    if res.returncode != 0:
        raise RuntimeError(f"{op} failed for {payload.name}: {res.stderr.strip() or res.stdout.strip()}")
    return json.loads((output_dir / "result/receipt.json").read_text())


def table_rows(store: Path) -> dict:
    with closing(sqlite3.connect(store.resolve().as_uri() + "?mode=ro", uri=True)) as db:
        assert db.execute("PRAGMA quick_check").fetchone()[0] == "ok"
        out = {}
        for (table,) in db.execute("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name").fetchall():
            cols = [r[1] for r in db.execute(f'PRAGMA table_info("{table}")')]
            if "ZID" not in cols:
                continue
            cols = [c for c in cols if c not in ("Z_ENT", "Z_OPT")]
            rows = {}
            for row in db.execute("SELECT " + ",".join(f'"{c}"' for c in cols) + f' FROM "{table}"'):
                rec = {c: (v.hex() if isinstance(v, bytes) else v) for c, v in zip(cols, row)}
                rows[rec["ZID"]] = rec
            out[table] = rows
        return out


def assets_snapshot(folder: Path) -> dict:
    return {
        str(p.relative_to(folder)): sha256_file(p)
        for p in folder.rglob("*")
        if p.is_file() and any(part in ("MealPhotos", "_EXTERNAL_DATA") for part in p.relative_to(folder).parts)
    }


def main():
    ap = argparse.ArgumentParser()
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--preview-only", action="store_true")
    mode.add_argument("--apply", action="store_true")
    ap.add_argument("--baseline-dir", type=Path)
    ap.add_argument("--run-tag", default="r4-run")
    args = ap.parse_args()

    manifest = json.loads((OUT / "packet-manifest.json").read_text())
    item = manifest["packets"][0]
    day = item["localDay"]
    pkt_path = ROOT / item["file"]
    pkt = json.loads(pkt_path.read_text())

    sync_root = OUT / "sync" / args.run_tag
    day_dir = sync_root / day
    day_dir.mkdir(parents=True, exist_ok=True)

    print(f"=== [PREVIEW {day}] {item['title']} ===", flush=True)
    rc = run_exchange("daily-training-preview", pkt_path, day_dir / "preview")
    prev_json = day_dir / "preview/result/daily-training-preview.json"
    prev_data = json.loads(prev_json.read_text())
    summary = {
        "localDay": day,
        "title": item["title"],
        "receiptStatus": rc.get("status"),
        "receiptMessage": rc.get("message"),
        "newScheduleCount": prev_data.get("newScheduleCount"),
        "conflicts": prev_data.get("conflicts", []),
        "packetSHA256": prev_data.get("packetSHA256"),
    }
    print(json.dumps(summary, ensure_ascii=False, indent=2), flush=True)
    (sync_root / "preview-summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    if args.preview_only:
        return

    if not args.baseline_dir:
        raise SystemExit("--baseline-dir is required for --apply")

    if summary["conflicts"]:
        raise SystemExit(f"Blocked by preview conflicts; zero writes performed: {json.dumps(summary, ensure_ascii=False)}")

    apply_rc = run_exchange("daily-training-apply", prev_json, day_dir / "apply")
    run_exchange("daily-training-preview", pkt_path, day_dir / "repeat-preview")
    rep_prev = json.loads((day_dir / "repeat-preview/result/daily-training-preview.json").read_text())
    if rep_prev.get("conflicts") or rep_prev.get("newScheduleCount") != 0:
        raise RuntimeError(f"[{day}] Repeat preview failed: {rep_prev}")
    rep_apply = run_exchange("daily-training-apply", prev_json, day_dir / "repeat-apply")

    qpath = day_dir / "readback-query.json"
    qpath.write_text(json.dumps({"id": pkt["id"], "packetSHA256": prev_data["packetSHA256"]}, ensure_ascii=False, indent=2) + "\n")
    run_exchange("daily-training-readback", qpath, day_dir / "readback")
    rb = json.loads((day_dir / "readback/result/daily-training-readback.json").read_text())
    sched = rb["schedule"]
    assert sched["title"] == pkt["title"]
    assert sched["localDay"] == day
    assert [e["exerciseName"] for e in sched["exercises"]] == [e["displayName"] for e in pkt["exercises"]]
    assert sum(len(e["plannedSets"]) for e in sched["exercises"]) == item["setCount"]

    subprocess.run([
        "xcrun", "devicectl", "device", "process", "launch",
        "--device", DEV, "--terminate-existing", "--timeout", "45",
        "--json-output", str(sync_root / "normal-launch.json"), BUNDLE
    ], check=True, capture_output=True, text=True)

    post_dir = Path("/Users/edward/Library/Application Support/XFit/DeviceBackups/20261202-0830-shoulder-r4") / f"post-{args.run_tag}"
    post_support = post_dir / "phone-application-support"
    post_dir.mkdir(parents=True, exist_ok=True)
    subprocess.run([
        "xcrun", "devicectl", "device", "copy", "from",
        "--device", DEV, "--source", "Library/Application Support",
        "--destination", str(post_support),
        "--domain-type", "appGroupDataContainer",
        "--domain-identifier", GROUP,
        "--timeout", "60",
        "--json-output", str(post_dir / "copy-support.json"),
    ], check=True, capture_output=True, text=True)

    b_tables = table_rows(next(args.baseline_dir.rglob("*.store")))
    a_tables = table_rows(next(post_support.rglob("*.store")))
    assert b_tables.keys() == a_tables.keys()

    allowed_add = {"ZSCHEDULEDWORKOUT": 1, "ZWORKOUTTEMPLATE": 1, "ZTEMPLATEEXERCISE": item["exerciseCount"]}
    diffs = {}
    for tbl in sorted(b_tables):
        b_rows, a_rows = b_tables[tbl], a_tables[tbl]
        missing = set(b_rows) - set(a_rows)
        added = set(a_rows) - set(b_rows)
        if missing or len(added) != allowed_add.get(tbl, 0):
            raise RuntimeError(f"Row count mismatch on {tbl}: missing={len(missing)}, added={len(added)}")
        for k in b_rows:
            if b_rows[k] != a_rows[k]:
                changed_cols = {c for c in b_rows[k] if b_rows[k][c] != a_rows[k][c]}
                raise RuntimeError(f"Unexpected modification on {tbl} row {k}: cols={changed_cols}")
        diffs[tbl] = {"before": len(b_rows), "after": len(a_rows), "added": len(added)}

    assert assets_snapshot(args.baseline_dir) == assets_snapshot(post_support), "Assets changed!"
    verification = {
        "status": "PASS",
        "runTag": args.run_tag,
        "localDay": day,
        "id": pkt["id"],
        "title": pkt["title"],
        "packetSHA256": prev_data["packetSHA256"],
        "applyMessage": apply_rc.get("message"),
        "repeatPreviewNewCount": rep_prev["newScheduleCount"],
        "repeatApplyMessage": rep_apply.get("message"),
        "readbackVerified": True,
        "exerciseCount": len(sched["exercises"]),
        "setCount": item["setCount"],
        "conservation": {
            "status": "PASS",
            "tableCount": len(diffs),
            "totalRowsBefore": sum(v["before"] for v in diffs.values()),
            "totalRowsAfter": sum(v["after"] for v in diffs.values()),
            "totalRowsAdded": sum(v["added"] for v in diffs.values()),
            "assetFilesVerified": len(assets_snapshot(post_support)),
            "tableDiffs": diffs,
        },
    }
    (OUT / "sync-verification.json").write_text(json.dumps(verification, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("SYNC AND FULL CONSERVATION PASSED!")


if __name__ == "__main__":
    main()
