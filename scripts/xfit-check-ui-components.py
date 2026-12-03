#!/usr/bin/env python3
"""Static UI DesignSystem consistency guard for PeakEra (REQ-20261203-113512)."""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
APP_DIR = ROOT / "FitnessApp"
CATALOG_HTML = ROOT / "docs" / "design" / "组件图鉴.html"

DESIGN_SYSTEM_FILE = APP_DIR / "DesignSystem" / "AppTheme.swift"
TR01_FILE = APP_DIR / "App" / "Shell" / "EditorialHomeViews.swift"
PLAN_VIEW_FILE = APP_DIR / "Features" / "Plan" / "PlanView.swift"

WHITELISTED_BUTTON_STYLES = {
    ("FitnessApp/Features/Workout/ActiveWorkoutView.swift", "WorkoutCompletionButtonStyle"),
    ("FitnessApp/Features/Workout/ActiveWorkoutView.swift", "WorkoutSetCountButtonStyle"),
    ("FitnessApp/Features/Schedule/ScheduleView.swift", "CalendarDayButtonStyle"),
    ("FitnessApp/Features/Plan/ScheduledPlanEditor.swift", "CandidateButtonStyle"),
}

BANNED_HEX_RE = re.compile(r"(?i)#?(E8FAC2|EFFFD0|F6FBF8)")
SYSTEM_BORDERED_BUTTON_RE = re.compile(r"\.buttonStyle\(\s*\.(?:bordered|borderedProminent)\s*\)")
CUSTOM_BUTTON_STYLE_RE = re.compile(r"\bstruct\s+(\w+)\s*:\s*ButtonStyle\b")
HAND_ROLLED_SEARCH_RE = re.compile(r'UISearchBar\b|Image\(\s*systemName:\s*"magnifyingglass"\s*\)')
STRAY_FONT_STYLE_RE = re.compile(r"\.italic\(\)|design:\s*\.rounded|\.weight\(\.black\)")


def rel(path: Path) -> str:
    return path.relative_to(ROOT).as_posix()


def main() -> int:
    violations: list[str] = []
    swift_files = sorted(APP_DIR.rglob("*.swift"))

    for path in swift_files:
        rpath = rel(path)
        lines = path.read_text(encoding="utf-8").splitlines()
        is_ds = path == DESIGN_SYSTEM_FILE
        is_tr01 = path == TR01_FILE

        for lineno, line in enumerate(lines, start=1):
            if BANNED_HEX_RE.search(line):
                violations.append(f"[BANNED_COLOR] {rpath}:{lineno}: {line.strip()}")

            if SYSTEM_BORDERED_BUTTON_RE.search(line):
                violations.append(f"[SYSTEM_BORDERED_BUTTON] {rpath}:{lineno}: {line.strip()}")

            if not is_ds:
                if HAND_ROLLED_SEARCH_RE.search(line):
                    violations.append(f"[HAND_ROLLED_SEARCH] {rpath}:{lineno}: {line.strip()}")

                match = CUSTOM_BUTTON_STYLE_RE.search(line)
                if match:
                    style_name = match.group(1)
                    if (rpath, style_name) not in WHITELISTED_BUTTON_STYLES:
                        violations.append(
                            f"[UNREGISTERED_BUTTON_STYLE] {rpath}:{lineno}: {style_name}"
                        )

            if not is_ds and not is_tr01 and STRAY_FONT_STYLE_RE.search(line):
                violations.append(f"[TYPOGRAPHY_DRIFT] {rpath}:{lineno}: {line.strip()}")

    if CATALOG_HTML.exists():
        html_text = CATALOG_HTML.read_text(encoding="utf-8")
        for match in BANNED_HEX_RE.finditer(html_text):
            violations.append(f"[BANNED_COLOR] {rel(CATALOG_HTML)}: found {match.group(0)}")
    else:
        violations.append(f"[MISSING_CATALOG] {rel(CATALOG_HTML)} does not exist")

    plan_text = PLAN_VIEW_FILE.read_text(encoding="utf-8")
    if "ExerciseArtworkView(" not in plan_text:
        violations.append(
            f"[MISSING_EXERCISE_ARTWORK] {rel(PLAN_VIEW_FILE)} must render ExerciseArtworkView in exercise rows"
        )

    if violations:
        print(f"UI Component Guard FAILED ({len(violations)} violation(s)):")
        for item in violations:
            print(f"  - {item}")
        return 1

    print(
        f"UI Component Guard PASSED ({len(swift_files)} Swift files + catalog checked; "
        f"0 system bordered buttons, 0 banned colors, 0 hand-rolled search bars, "
        f"0 unregistered ButtonStyles, 0 typography drifts)."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
