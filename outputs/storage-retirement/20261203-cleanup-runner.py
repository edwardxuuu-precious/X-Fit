#!/usr/bin/env python3
"""Audited T1 + T2 project storage slimming and Git repair runner (REQ-20261203-125544).

Strict redlines:
- Never deletes active worktree /private/tmp/xfit-plan-first-defaults-20261201
- Never deletes hardcoded unit-test fixtures (20261201-114203, 20260902-*, notes-import/*, 2026-11-16-remaining-r3)
- Never deletes latest phone snapshot (20261203-124218), legacy-documents, or recent 20261130..20261203 backups
- Never rewrites any Git branch/tag commit history
"""
import datetime
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path("/Users/edward/Documents/ChatGPT/Fitness App")
APP_SUPPORT = Path("/Users/edward/Library/Application Support/XFit")
CODEX_WT = Path("/Users/edward/.codex/worktrees")
TMP_DIR = Path("/private/tmp")
LEDGER_PATH = ROOT / "outputs/storage-retirement/20261203-project-cleanup.json"

PROTECTED_PATHS = [
    TMP_DIR / "xfit-plan-first-defaults-20261201",
    ROOT / "artifacts/simulator-real-data/20261201-114203/phone-source/phone-application-support",
    ROOT / "artifacts/simulator-real-data/20261203-124218/phone-source",
    ROOT / "outputs/stage-validation/20260902-template-bilingual-volume-device/agent-acceptance/device-data/pre-test/default.store",
    ROOT / "outputs/notes-import/20260831/notes-workouts-2026-08.csv",
    ROOT / "outputs/notes-import/20260909/confirmed-notes-sync.json",
    ROOT / "outputs/notes-import/20260914/confirmed-notes-increment-v2.json",
    ROOT / "outputs/training-plan/2026-11-16-remaining-r3",
    APP_SUPPORT / "DeviceBackups/legacy-documents",
    APP_SUPPORT / "DeviceBackups/20261203-1238-notes-dec2",
]

KEEP_DEVICE_BACKUP_PREFIXES = (
    "legacy-documents",
    "20261130-",
    "20261201-",
    "20261202-",
    "20261203-",
)
KEEP_DEVICE_BACKUP_MILESTONES = {
    "20261108-lower-week-r2-volume28",
    "20261116-remaining-r3",
    "20261124-ui-phone93.x85vqpgw",
    "20261127-exercise-order-phone97-wifi.OjeYwzsF",
}


def dir_bytes(path: Path) -> int:
    if not path.exists():
        return 0
    if path.is_file() or path.is_symlink():
        try:
            return path.lstat().st_size
        except OSError:
            return 0
    total = 0
    for root, dirs, files in os.walk(path, followlinks=False):
        for name in files:
            p = Path(root) / name
            try:
                total += p.lstat().st_size
            except OSError:
                pass
    return total


def du_kb(path: Path) -> int:
    if not path.exists():
        return 0
    res = subprocess.run(["du", "-sk", str(path)], capture_output=True, text=True)
    if res.returncode != 0 or not res.stdout.strip():
        return 0
    return int(res.stdout.split()[0])


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def is_protected(target: Path) -> bool:
    t = target.resolve()
    for p in PROTECTED_PATHS:
        pr = p.resolve() if p.exists() else p
        if t == pr or str(pr).startswith(str(t) + os.sep):
            return True
    return False


def safe_remove(target: Path, removed_log: list, reason: str):
    if not target.exists() and not target.is_symlink():
        return 0
    if is_protected(target):
        raise RuntimeError(f"REFUSED TO DELETE PROTECTED PATH: {target}")
    kb = du_kb(target)
    if target.is_dir() and not target.is_symlink():
        shutil.rmtree(target)
    else:
        target.unlink()
    removed_log.append({"path": str(target), "freedKB": kb, "reason": reason})
    return kb


def snapshot_usage() -> dict:
    tmp_dirs = sorted(TMP_DIR.glob("xfit*"))
    return {
        "workspace_kb": du_kb(ROOT),
        "workspace_artifacts_kb": du_kb(ROOT / "artifacts"),
        "workspace_git_kb": du_kb(ROOT / ".git"),
        "workspace_outputs_kb": du_kb(ROOT / "outputs"),
        "tmp_xfit_count": len(tmp_dirs),
        "tmp_xfit_kb": sum(du_kb(p) for p in tmp_dirs),
        "app_support_device_backups_kb": du_kb(APP_SUPPORT / "DeviceBackups"),
        "app_support_release_candidates_kb": du_kb(APP_SUPPORT / "ReleaseCandidates"),
        "app_support_simulator_backups_kb": du_kb(APP_SUPPORT / "SimulatorBackups"),
        "app_support_device_builds_kb": du_kb(APP_SUPPORT / "DeviceBuilds"),
        "codex_worktrees_xfit_kb": sum(du_kb(p) for p in sorted(CODEX_WT.glob("xfit*"))),
    }


def main():
    for p in PROTECTED_PATHS:
        assert p.exists(), f"Expected protected path missing before run: {p}"

    before = snapshot_usage()
    removed = []
    retired_pointers = []
    git_actions = []

    # === T1.1: /private/tmp/xfit* (excluding active worktree) ===
    for p in sorted(TMP_DIR.glob("xfit*")):
        if p.name == "xfit-plan-first-defaults-20261201":
            continue
        safe_remove(p, removed, "T1_tmp_xfit_build_cache")

    # === T1.2: ~/Library/Application Support/XFit/{ReleaseCandidates,DeviceBuilds,SimulatorBackups} ===
    for sub in ("ReleaseCandidates", "DeviceBuilds", "SimulatorBackups"):
        folder = APP_SUPPORT / sub
        if folder.exists():
            for child in sorted(folder.iterdir()):
                safe_remove(child, removed, f"T1_app_support_{sub}")

    # === T1.3: artifacts/stage-validation & artifacts/simulator-real-data ===
    sv_root = ROOT / "artifacts/stage-validation"
    if sv_root.exists():
        # Keep all text/json/tsv logs & keep latest device run 20261203-peakera-phone108 completely intact
        for xc in sorted(sv_root.rglob("*.xcresult")):
            safe_remove(xc, removed, "T1_artifacts_stage_validation_xcresult")
        for run_dir in sorted(sv_root.iterdir()):
            if not run_dir.is_dir():
                continue
            if run_dir.name == "20261203-peakera-phone108":
                continue
            dd = run_dir / "device-data"
            if dd.exists():
                safe_remove(dd, removed, "T1_artifacts_stage_validation_old_device_data")

    sim_root = ROOT / "artifacts/simulator-real-data"
    if sim_root.exists():
        keep_sim = {"20261203-124218", "20261201-114203"}
        for child in sorted(sim_root.iterdir()):
            if child.name in keep_sim:
                continue
            safe_remove(child, removed, "T1_artifacts_old_simulator_snapshot")

    # === T1.4: Git broken iCloud refs + stale refs/codex/* + git gc --prune=now ===
    subprocess.run(["git", "-C", str(ROOT), "merge-base", "--is-ancestor", "b2ec4ab9", "main"], check=True)
    # Remove broken duplicate "* 2*" refs and quarantine folder
    for broken in [
        ROOT / ".git/refs/heads/main 2",
        ROOT / ".git/refs/remotes/origin/main 2",
        ROOT / ".git/refs/codex/turn-diffs/checkpoints 2",
        ROOT / ".git/codex-ref-quarantine",
    ]:
        if broken.exists():
            kb = safe_remove(broken, removed, "T1_git_broken_icloud_ref")
            git_actions.append({"action": "remove_broken_ref", "path": str(broken), "freedKB": kb})

    # Delete stale refs/codex/* checkpoint refs (does NOT touch refs/heads, refs/remotes, refs/tags)
    codex_refs = subprocess.check_output(
        ["git", "-C", str(ROOT), "for-each-ref", "--format=%(refname)", "refs/codex/"], text=True
    ).splitlines()
    for ref in codex_refs:
        if ref.startswith("refs/codex/"):
            subprocess.run(["git", "-C", str(ROOT), "update-ref", "-d", ref], check=True)
    git_actions.append({"action": "delete_stale_codex_refs", "count": len(codex_refs)})

    # === T2.4 (run before git gc so unlinked worktrees release objects too!): Clean old Nov 2 Codex glass worktrees ===
    for wt_name in ("xfit-workout-glass", "xfit-completion-glass"):
        wt_parent = CODEX_WT / wt_name
        wt_checkout = wt_parent / "Fitness App"
        if wt_checkout.exists():
            subprocess.run(["git", "-C", str(ROOT), "worktree", "unlock", str(wt_checkout)], capture_output=True)
            res = subprocess.run(["git", "-C", str(ROOT), "worktree", "remove", "--force", str(wt_checkout)], capture_output=True, text=True)
            git_actions.append({"action": "worktree_remove", "path": str(wt_checkout), "exit": res.returncode})
        if wt_parent.exists():
            safe_remove(wt_parent, removed, "T2_codex_old_nov2_worktree")
    for empty_wt in sorted(CODEX_WT.glob("xfit*")):
        if empty_wt.is_dir() and not any(empty_wt.iterdir()):
            safe_remove(empty_wt, removed, "T2_codex_empty_worktree_dir")
    subprocess.run(["git", "-C", str(ROOT), "worktree", "prune"], check=True)

    # Expire reflog only for unreachable objects? Safer: keep normal reflogs for main, just prune unreachable blobs/trees via git gc --prune=now
    # Note: git reflog expire --expire-unreachable=now --all clears old unreachable reflog entries while preserving reachable commits on all branches!
    subprocess.run(["git", "-C", str(ROOT), "reflog", "expire", "--expire-unreachable=now", "--all"], check=True)
    subprocess.run(["git", "-C", str(ROOT), "gc", "--prune=now"], check=True)
    git_actions.append({"action": "git_gc_prune_now", "status": "completed"})

    # === T2.1: DeviceBackups slimming ===
    db_root = APP_SUPPORT / "DeviceBackups"
    if db_root.exists():
        for child in sorted(db_root.iterdir()):
            name = child.name
            if name.startswith("."):
                continue
            if any(name.startswith(pref) for pref in KEEP_DEVICE_BACKUP_PREFIXES) or name in KEEP_DEVICE_BACKUP_MILESTONES:
                continue
            safe_remove(child, removed, "T2_device_backups_pre_20261130_redundant")

    # === T2.2: Retire outputs/refactoring .xcresult.tar.gz (summaries already saved) & duplicate zip ===
    ref_val = ROOT / "outputs/refactoring/20261110-project-structure/validation"
    for tar_name, summary_name in [
        ("unit-checks.xcresult.tar.gz", "../unit-summary.json"),
        ("unit-baseline.xcresult.tar.gz", "../baseline-unit-summary.json"),
    ]:
        tar_path = ref_val / tar_name
        sum_path = (ref_val / summary_name).resolve()
        if tar_path.exists():
            assert sum_path.exists(), f"Missing summary {sum_path}"
            pointer = {
                "retiredAt": datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(timespec="seconds"),
                "requirementID": "REQ-20261203-125544",
                "originalFile": str(tar_path.relative_to(ROOT)),
                "byteSize": tar_path.stat().st_size,
                "sha256": sha256_file(tar_path),
                "retainedSummary": str(sum_path.relative_to(ROOT)),
                "note": "历史 xcresult 原始归档包已退役瘦身；完整单元测试摘要与前后基线对比保留在 retainedSummary 中，不能由本指针恢复原包。",
            }
            ptr_path = ref_val / f"{tar_name}.retired-20261203.json"
            ptr_path.write_text(json.dumps(pointer, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            retired_pointers.append(str(ptr_path.relative_to(ROOT)))
            safe_remove(tar_path, removed, "T2_outputs_refactoring_xcresult_tar_gz")

    dup_zip = ROOT / "outputs/exercise-review/X-Fit动作库与原图-2026-11-18.zip"
    extracted_dir = ROOT / "outputs/exercise-review/2026-11-18"
    if dup_zip.exists():
        assert extracted_dir.exists() and any(extracted_dir.iterdir()), "Extracted exercise-review/2026-11-18 missing!"
        pointer = {
            "retiredAt": datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(timespec="seconds"),
            "requirementID": "REQ-20261203-125544",
            "originalFile": str(dup_zip.relative_to(ROOT)),
            "byteSize": dup_zip.stat().st_size,
            "sha256": sha256_file(dup_zip),
            "retainedDirectory": str(extracted_dir.relative_to(ROOT)),
            "note": "该压缩包为 2026-11-18 目录的重复打包副本，已移除瘦身，完整展开内容保留在 retainedDirectory。",
        }
        ptr_path = ROOT / "outputs/exercise-review/X-Fit动作库与原图-2026-11-18.zip.retired-20261203.json"
        ptr_path.write_text(json.dumps(pointer, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        retired_pointers.append(str(ptr_path.relative_to(ROOT)))
        safe_remove(dup_zip, removed, "T2_outputs_duplicate_zip")

    # Verify all protected paths still exist after cleanup!
    for p in PROTECTED_PATHS:
        assert p.exists(), f"CRITICAL: protected path missing after cleanup: {p}"

    after = snapshot_usage()
    before_total_kb = (
        before["workspace_kb"] + before["tmp_xfit_kb"]
        + before["app_support_device_backups_kb"] + before["app_support_release_candidates_kb"]
        + before["app_support_simulator_backups_kb"] + before["app_support_device_builds_kb"]
        + before["codex_worktrees_xfit_kb"]
    )
    after_total_kb = (
        after["workspace_kb"] + after["tmp_xfit_kb"]
        + after["app_support_device_backups_kb"] + after["app_support_release_candidates_kb"]
        + after["app_support_simulator_backups_kb"] + after["app_support_device_builds_kb"]
        + after["codex_worktrees_xfit_kb"]
    )

    ledger = {
        "requirementID": "REQ-20261203-125544",
        "executedAt": datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(timespec="seconds"),
        "before": before,
        "after": after,
        "summary": {
            "beforeTotalGB": round(before_total_kb / (1024 * 1024), 2),
            "afterTotalGB": round(after_total_kb / (1024 * 1024), 2),
            "freedTotalGB": round((before_total_kb - after_total_kb) / (1024 * 1024), 2),
            "removedItemCount": len(removed),
            "retiredPointerCount": len(retired_pointers),
        },
        "protectedPathsVerified": [str(p) for p in PROTECTED_PATHS],
        "gitActions": git_actions,
        "retiredPointers": retired_pointers,
        "removed": removed,
    }
    LEDGER_PATH.write_text(json.dumps(ledger, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({
        "before": before,
        "after": after,
        "summary": ledger["summary"],
        "gitActions": git_actions,
        "retiredPointers": retired_pointers,
    }, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
