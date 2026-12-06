#!/usr/bin/env bash

set -u
set -o pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
mode="${1:-help}"

simulator_name="${XFIT_SIMULATOR_NAME:-iPhone 17}"
xcode_project="${XFIT_XCODE_PROJECT:-FitnessApp.xcodeproj}"
build_jobs="${XFIT_BUILD_JOBS:-2}"
if ! [[ "$build_jobs" =~ ^[1-9][0-9]*$ ]] || (( build_jobs > 16 )); then
  echo "XFIT_BUILD_JOBS 必须为 1–16。" >&2
  exit 2
fi
device_id="${XFIT_DEVICE_ID:-}"
app_group="${XFIT_APP_GROUP:-group.com.edward.FitnessApp}"
bundle_id="${XFIT_BUNDLE_ID:-com.edward.FitnessApp}"
allow_device_install="${XFIT_ALLOW_DEVICE_INSTALL:-0}"
allow_device_tests="${XFIT_ALLOW_DEVICE_TESTS:-0}"
allow_device_ui_tests="${XFIT_ALLOW_DEVICE_UI_TESTS:-1}"
if [[ "$allow_device_ui_tests" != "0" && "$allow_device_ui_tests" != "1" ]]; then
  echo "XFIT_ALLOW_DEVICE_UI_TESTS must be 0 or 1." >&2
  exit 2
fi
run_id="${XFIT_RUN_ID:-$(date '+%Y%m%d-%H%M%S')}"
artifact_dir="${XFIT_ARTIFACT_DIR:-$repo_root/artifacts/stage-validation/$run_id}"
report_dir="${XFIT_REPORT_DIR:-$repo_root/outputs/stage-validation/$run_id}"
# Keep signed build products outside Documents/iCloud/File Provider paths.
# Extended attributes added there can make codesign reject embedded extensions.
custom_derived_path="${XFIT_DERIVED_PATH:-}"
derived_path="${custom_derived_path:-/tmp/xfit-stage-validation-$run_id}"
keep_tmp_derived="${XFIT_KEEP_TMP_DERIVED:-0}"
prune_passing_xcresult="${XFIT_PRUNE_PASSING_XCRESULT:-0}"
if [[ "$keep_tmp_derived" != "0" && "$keep_tmp_derived" != "1" ]]; then
  echo "XFIT_KEEP_TMP_DERIVED must be 0 or 1." >&2
  exit 2
fi
if [[ "$prune_passing_xcresult" != "0" && "$prune_passing_xcresult" != "1" ]]; then
  echo "XFIT_PRUNE_PASSING_XCRESULT must be 0 or 1." >&2
  exit 2
fi
result_rows="$artifact_dir/results.tsv"

cleanup_tmp_derived() {
  if [[ -z "$custom_derived_path" && "$keep_tmp_derived" == "0" && "$derived_path" == /tmp/xfit-stage-validation-* && -d "$derived_path" ]]; then
    rm -rf "$derived_path"
  fi
}

prune_passing_xcresults() {
  if [[ "$prune_passing_xcresult" == "1" && "${overall:-1}" == "0" ]]; then
    for bundle in "$artifact_dir"/non-device-unit.xcresult "$artifact_dir"/non-device-ui.xcresult "$artifact_dir"/device-unit.xcresult "$artifact_dir"/device-ui.xcresult; do
      if [[ -d "$bundle" ]]; then
        rm -rf "$bundle"
      fi
    done
  fi
}

usage() {
  cat <<'USAGE'
X-Fit 阶段完整测试入口

用法：
  scripts/xfit-stage-validation.sh non-device
  XFIT_DEVICE_ID='<device-id>' scripts/xfit-stage-validation.sh device
  XFIT_DEVICE_ID='<device-id>' XFIT_ALLOW_DEVICE_INSTALL=1 XFIT_ALLOW_DEVICE_TESTS=1 scripts/xfit-stage-validation.sh all
  scripts/xfit-stage-validation.sh dry-run

模式：
  non-device  静态检查、后端、Simulator 全量单元/UI、通用 iPhoneOS Release 构建
  device      真机预检、活动数据备份、签名构建；安装和真机 XCTest 需显式开关
  all         先 non-device，全部通过后再 device
  dry-run     仅展示将执行的 Gate，不运行构建、测试或设备写入

安全开关：
  XFIT_ALLOW_DEVICE_INSTALL=1  允许覆盖安装并启动；脚本永不卸载或清容器
  XFIT_ALLOW_DEVICE_TESTS=1    允许运行真机单元与 UI 测试
  XFIT_ALLOW_DEVICE_UI_TESTS=0 对已确认暂缓的真机UI记BLOCKED_ENV，单元/恢复/守恒仍执行（默认1）

可选变量：
  XFIT_BUILD_JOBS（默认 2；限制编译并发，不减少测试范围）
  XFIT_SIMULATOR_NAME、XFIT_APP_GROUP、XFIT_BUNDLE_ID、XFIT_RUN_ID
  XFIT_UI_STRESS_CYCLES（默认 5；明确专项压力测试时设为 50）
  XFIT_ARTIFACT_DIR、XFIT_REPORT_DIR、XFIT_DERIVED_PATH、XFIT_XCODE_PROJECT
  XFIT_KEEP_TMP_DERIVED=1      保留默认 /tmp 临时 DerivedData（默认 0，脚本退出时自动清理防占满空间）
  XFIT_PRUNE_PASSING_XCRESULT=1 全部 Gate 通过且摘要/日志落盘后清理大体积 .xcresult（失败时绝不清理）
USAGE
}

record_result() {
  printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$result_rows"
}

run_step() {
  step_id="$1"
  label="$2"
  shift 2
  log_file="$artifact_dir/${step_id}.log"
  echo "[$step_id] $label"
  if "$@" >"$log_file" 2>&1; then
    record_result "$step_id" "PASS" "$label" "$log_file"
    return 0
  else
    exit_code=$?
    record_result "$step_id" "FAIL" "$label" "$log_file (exit=$exit_code)"
    return "$exit_code"
  fi
}

run_environment_step() {
  step_id="$1"
  label="$2"
  shift 2
  log_file="$artifact_dir/${step_id}.log"
  echo "[$step_id] $label"
  if "$@" >"$log_file" 2>&1; then
    record_result "$step_id" "PASS" "$label" "$log_file"
    return 0
  else
    exit_code=$?
    record_result "$step_id" "BLOCKED_ENV" "$label" "$log_file (exit=$exit_code)"
    return "$exit_code"
  fi
}

record_not_run() {
  record_result "$1" "$2" "$3" "$4"
  echo "[$1] $2 — $3"
}

copy_device_store() {
  label="$1"
  destination="$artifact_dir/device-data/$label"
  mkdir -p "$destination"
  xcrun devicectl device copy from \
    --device "$device_id" \
    --source 'Library/Application Support' \
    --destination "$destination" \
    --domain-type appGroupDataContainer \
    --domain-identifier "$app_group" \
    --timeout 60 \
    --json-output "$artifact_dir/${label}-copy.json"
}

audit_device_store() {
  label="$1"
  source_dir="$artifact_dir/device-data/$label"
  audit_dir="$artifact_dir/device-audit/$label"
  python3 "$script_dir/xfit-audit-store.py" audit "$source_dir" "$audit_dir"
}

compare_device_counts() {
  before_label="$1"
  after_label="$2"
  before_dir="$artifact_dir/device-audit/$before_label"
  after_dir="$artifact_dir/device-audit/$after_label"
  comparison_txt="$artifact_dir/device-audit/${before_label}-to-${after_label}.txt"
  comparison_json="$artifact_dir/device-audit/${before_label}-to-${after_label}.json"
  python3 "$script_dir/xfit-audit-store.py" compare "$before_dir" "$after_dir" "$comparison_txt" "$comparison_json"
}

readback_device_app() {
  readback_json="$1"
  xcrun devicectl device info apps \
    --device "$device_id" \
    --bundle-id "$bundle_id" \
    --timeout 60 \
    --json-output "$readback_json" || return 1
  jq -e --arg bid "$bundle_id" '.result.apps[] | select(.bundleIdentifier == $bid) | {name, bundleIdentifier, version, bundleVersion}' "$readback_json"
}

launch_device_app_with_lock_triage() {
  step_id="$1"
  label="$2"
  launch_json="$3"
  lock_json="$4"
  log_file="$artifact_dir/${step_id}.log"
  before_crashes_json="${launch_json%.json}-crashes-before.json"
  after_crashes_json="${launch_json%.json}-crashes-after.json"
  before_crashes_txt="${launch_json%.json}-crashes-before.txt"
  after_crashes_txt="${launch_json%.json}-crashes-after.txt"
  procs_json="${launch_json%.json}-processes.json"
  echo "[$step_id] $label"
  xcrun devicectl device info files \
    --device "$device_id" \
    --domain-type systemCrashLogs \
    --timeout 30 \
    --json-output "$before_crashes_json" >"$before_crashes_txt" 2>&1 || true

  if xcrun devicectl device process launch --device "$device_id" --terminate-existing --timeout 60 --json-output "$launch_json" "$bundle_id" >"$log_file" 2>&1; then
    sleep 3
    procs_ok=0
    crashes_ok=0
    if xcrun devicectl device info processes --device "$device_id" --timeout 30 --json-output "$procs_json" >/dev/null 2>>"$log_file"; then
      procs_ok=1
    fi
    if xcrun devicectl device info files --device "$device_id" --domain-type systemCrashLogs --timeout 30 --json-output "$after_crashes_json" >"$after_crashes_txt" 2>&1; then
      crashes_ok=1
    fi
    if python3 - "$launch_json" "$procs_json" "$before_crashes_json" "$before_crashes_txt" "$after_crashes_json" "$after_crashes_txt" "$procs_ok" "$crashes_ok" >>"$log_file" 2>&1 <<'PY'
import json, os, pathlib, re, sys

launch_path, procs_path, before_j, before_t, after_j, after_t, procs_ok, crashes_ok = sys.argv[1:9]
procs_ok = procs_ok == "1"
crashes_ok = crashes_ok == "1"

def load_json(path):
    p = pathlib.Path(path)
    if not p.exists():
        return {}
    try:
        return json.loads(p.read_text())
    except Exception:
        return {}

def extract_ips(json_path, txt_path):
    found = set()
    data = load_json(json_path)
    def walk(obj):
        if isinstance(obj, dict):
            for k, v in obj.items():
                if isinstance(v, str) and re.search(r"FitnessApp[^/]*\.ips$", v):
                    found.add(os.path.basename(v))
                else:
                    walk(v)
        elif isinstance(obj, list):
            for item in obj:
                walk(item)
    walk(data)
    if not found and pathlib.Path(txt_path).exists():
        for m in re.findall(r"(?:Retired/)?(FitnessApp[^\s/]*\.ips)", pathlib.Path(txt_path).read_text()):
            found.add(os.path.basename(m))
    return found

launch = load_json(launch_path)
launched_pid = launch.get("result", {}).get("process", {}).get("processIdentifier")
if not procs_ok or not crashes_ok:
    print(f"LIVENESS CHECK FAILED: procs_ok={procs_ok} crashes_ok={crashes_ok} launched_pid={launched_pid}")
    sys.exit(1)

procs = load_json(procs_path).get("result", {}).get("runningProcesses", [])
alive = False
matched_proc = None
for proc in procs:
    pid = proc.get("processIdentifier")
    exe = proc.get("executable") or ""
    if (launched_pid is not None and pid == launched_pid) or "FitnessApp.app/FitnessApp" in exe:
        alive = True
        matched_proc = {"pid": pid, "executable": exe}
        break

before_ips = extract_ips(before_j, before_t)
after_ips = extract_ips(after_j, after_t)
new_ips = sorted(after_ips - before_ips)
print(f"POST-LAUNCH LIVENESS (3s): launched_pid={launched_pid} alive={alive} matched={matched_proc} new_crashes={new_ips}")
if not alive or new_ips:
    sys.exit(1)
PY
    then
      record_result "$step_id" "PASS" "${label}（3s 存活 + 0 新崩溃）" "$log_file"
      return 0
    else
      record_result "$step_id" "FAIL" "${label}（启动后进程退出或产生新崩溃日志）" "$log_file"
      return 1
    fi
  else
    launch_exit=$?
    if xcrun devicectl device info lockState --device "$device_id" --timeout 30 --json-output "$lock_json" >>"$log_file" 2>&1; then
      if [[ "$(jq -r '.result.passcodeRequired // false' "$lock_json")" == "true" ]]; then
        record_result "$step_id" "BLOCKED_ENV" "$label" "$log_file (Locked: passcodeRequired=true; 安装与版本回读已完成，待本人解锁打开)"
        return 0
      fi
    fi
    record_result "$step_id" "FAIL" "$label" "$log_file (exit=$launch_exit)"
    return "$launch_exit"
  fi
}

verify_device_online() {
  details_file="$artifact_dir/device-details.json"
  xcrun devicectl device info details \
    --device "$device_id" \
    --timeout 60 \
    --json-output "$details_file" || return 1

  tunnel_state="$(jq -r '.result.connectionProperties.tunnelState // "unknown"' "$details_file")"
  ddi_available="$(jq -r '.result.deviceProperties.ddiServicesAvailable // false' "$details_file")"
  if [[ "$tunnel_state" != "connected" || "$ddi_available" != "true" ]]; then
    echo "真机开发通道不可用：tunnelState=${tunnel_state}，ddiServicesAvailable=${ddi_available}" >&2
    return 1
  fi
  lock_file="$artifact_dir/device-lock-state.json"
  xcrun devicectl device info lockState --device "$device_id" --timeout 30 --json-output "$lock_file" || return 1
  if [[ "$(jq -r '.result.passcodeRequired' "$lock_file")" != "false" ]]; then
    echo "设备仍需本人解锁；开发通道连接不等于屏幕已解锁，未开始安装或数据写入。" >&2
    return 1
  fi
}

non_device_suite() {
  local_failed=0
  run_step N01 "Git diff 空白与冲突标记检查" git diff --check || local_failed=1
  run_step N02 "Xcode 工程与 Scheme 可读" xcodebuild -project "$xcode_project" -scheme FitnessApp -list || local_failed=1

  if [[ -f EquipmentRecognitionBackend/package.json ]]; then
    run_step N03 "器械识别后端全量测试" npm --prefix EquipmentRecognitionBackend test || local_failed=1
  else
    record_not_run N03 NOT_RUN "器械识别后端不存在" "-"
  fi
  run_step N03B "Mac 餐食交换安全测试" python3 -m unittest discover -s scripts/tests -v || local_failed=1

  run_step N04 "Simulator App 构建" \
    xcodebuild build \
      -jobs "$build_jobs" \
      -project "$xcode_project" \
      -scheme FitnessApp \
      -destination "platform=iOS Simulator,name=$simulator_name" \
      -derivedDataPath "$derived_path" \
      CODE_SIGNING_ALLOWED=NO || local_failed=1

  run_step N05 "Simulator 全量单元测试" \
    xcodebuild test \
      -jobs "$build_jobs" \
      -parallel-testing-enabled NO \
      -collect-test-diagnostics never \
      -project "$xcode_project" \
      -scheme FitnessApp \
      -destination "platform=iOS Simulator,name=$simulator_name" \
      -derivedDataPath "$derived_path" \
      -resultBundlePath "$artifact_dir/non-device-unit.xcresult" \
      -only-testing:FitnessAppTests \
      CODE_SIGNING_ALLOWED=NO || local_failed=1

  run_step N06 "Simulator 全量 UI 测试" \
    xcodebuild test \
      -jobs "$build_jobs" \
      -parallel-testing-enabled NO \
      -collect-test-diagnostics never \
      -project "$xcode_project" \
      -scheme FitnessApp \
      -destination "platform=iOS Simulator,name=$simulator_name" \
      -derivedDataPath "$derived_path" \
      -resultBundlePath "$artifact_dir/non-device-ui.xcresult" \
      -only-testing:FitnessAppUITests \
      CODE_SIGNING_ALLOWED=NO || local_failed=1

  run_step N07 "通用 iPhoneOS Release 无签名构建" \
    xcodebuild build \
      -jobs "$build_jobs" \
      -project "$xcode_project" \
      -scheme FitnessApp \
      -configuration Release \
      -destination 'generic/platform=iOS' \
      -derivedDataPath "$derived_path" \
      CODE_SIGNING_ALLOWED=NO || local_failed=1

  return "$local_failed"
}

device_suite() {
  if [[ -z "$device_id" ]]; then
    record_not_run D00 BLOCKED_ENV "未设置 XFIT_DEVICE_ID" "真机阶段未开始"
    return 2
  fi

  local_failed=0
  if ! run_environment_step D00 "真机在线与开发服务预检" verify_device_online; then
    record_not_run D01 NOT_RUN "真机开发通道不可用，未读取活动 App Group" "依赖 D00"
    record_not_run D02 NOT_RUN "未执行安装前 SQLite 完整性与核心计数" "依赖 D01"
    record_not_run D03 NOT_RUN "设备预检失败，停止后续真机步骤" "-"
    record_unreached_device_steps "依赖 D00；未安装或写入产品数据"
    return 1
  fi
  run_step D01 "安装前活动 App Group 只读备份" copy_device_store pre-install || local_failed=1
  run_step D02 "安装前全库 25 表 WAL 完整性与计数" audit_device_store pre-install || local_failed=1

  if (( local_failed != 0 )); then
    record_not_run D03 NOT_RUN "设备或活动数据预检失败，停止后续真机步骤" "-"
    record_unreached_device_steps "依赖 D01/D02；未安装或写入产品数据"
    return 1
  fi

  run_step D03 "真机签名 Release 构建" \
    xcodebuild build \
      -jobs "$build_jobs" \
      -project "$xcode_project" \
      -scheme FitnessApp \
      -configuration Release \
      -destination "id=$device_id" \
      -derivedDataPath "$derived_path" \
      -allowProvisioningUpdates || local_failed=1

  signed_app="$derived_path/Build/Products/Release-iphoneos/FitnessApp.app"
  if [[ -d "$signed_app" ]]; then
    run_step D04 "签名、entitlements 与版本回读" /bin/bash -c \
      "codesign --verify --deep --strict '$signed_app' && codesign -d --entitlements :- '$signed_app' && /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' '$signed_app/Info.plist' && /usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' '$signed_app/Info.plist'" || local_failed=1
  else
    record_not_run D04 NOT_RUN "未生成签名 App" "$signed_app"
    local_failed=1
  fi

  if [[ "$allow_device_install" != "1" ]]; then
    record_not_run D05A NOT_RUN "未授权覆盖安装" "设置 XFIT_ALLOW_DEVICE_INSTALL=1"
    record_not_run D05B NOT_RUN "已装版本与显示名回读" "依赖 D05A"
    record_not_run D05C NOT_RUN "真机启动与锁屏分诊" "依赖 D05A"
    record_not_run D06 NOT_RUN "安装后活动数据回读" "依赖 D05A"
  elif (( local_failed == 0 )); then
    run_step D05A "真机覆盖安装（不卸载、不清容器）" \
      xcrun devicectl device install app --device "$device_id" "$signed_app" --timeout 120 --json-output "$artifact_dir/device-install.json" || local_failed=1
    if (( local_failed == 0 )); then
      run_step D05B "已装版本与显示名回读" readback_device_app "$artifact_dir/device-app-readback.json" || local_failed=1
      launch_device_app_with_lock_triage D05C "真机启动与锁屏分诊" "$artifact_dir/device-launch.json" "$artifact_dir/device-launch-lock-state.json" || local_failed=1
      run_step D06A "安装后活动 App Group 只读备份" copy_device_store post-install || local_failed=1
      run_step D06B "安装后全库 25 表 WAL 完整性与计数" audit_device_store post-install || local_failed=1
      run_step D06C "安装前后全库 25 表与原图守恒" compare_device_counts pre-install post-install || local_failed=1
    else
      record_not_run D05B NOT_RUN "覆盖安装失败，未回读版本" "依赖 D05A"
      record_not_run D05C NOT_RUN "覆盖安装失败，未尝试启动" "依赖 D05A"
      record_not_run D06 NOT_RUN "覆盖安装失败，未执行安装后数据回读" "依赖 D05A"
    fi
  else
    record_not_run D05A NOT_RUN "构建或签名门未通过，未安装" "依赖 D03/D04"
    record_not_run D05B NOT_RUN "未安装，未回读版本" "依赖 D05A"
    record_not_run D05C NOT_RUN "未安装，未尝试启动" "依赖 D05A"
    record_not_run D06 NOT_RUN "未安装，未执行安装后数据回读" "依赖 D05A"
  fi

  if [[ "$allow_device_tests" != "1" ]]; then
    record_not_run D07 NOT_RUN "未授权真机 XCTest" "设置 XFIT_ALLOW_DEVICE_TESTS=1"
  elif [[ "$allow_device_install" != "1" ]]; then
    record_not_run D07 NOT_RUN "真机测试要求先完成本次候选包覆盖安装" "启用两个真机开关"
  elif (( local_failed == 0 )); then
    run_step D07A "真机全量单元测试" \
      xcodebuild test \
      -jobs "$build_jobs" \
      -parallel-testing-enabled NO \
        -project "$xcode_project" \
        -scheme FitnessApp \
        -destination "id=$device_id" \
        -derivedDataPath "$derived_path" \
        -resultBundlePath "$artifact_dir/device-unit.xcresult" \
        -only-testing:FitnessAppTests \
        -collect-test-diagnostics never \
        -allowProvisioningUpdates || local_failed=1

    if [[ "$allow_device_ui_tests" == "1" ]]; then
      run_step D07B "真机全量 UI 测试" \
        xcodebuild test \
        -jobs "$build_jobs" \
        -parallel-testing-enabled NO \
          -project "$xcode_project" \
          -scheme FitnessApp \
          -destination "id=$device_id" \
          -derivedDataPath "$derived_path" \
          -resultBundlePath "$artifact_dir/device-ui.xcresult" \
          -only-testing:FitnessAppUITests \
          -collect-test-diagnostics never \
          -allowProvisioningUpdates || local_failed=1

    else
      record_not_run D07B BLOCKED_ENV "按已确认停止规则暂缓真机 UI" "XFIT_ALLOW_DEVICE_UI_TESTS=0; 不计为通过"
    fi

    run_step D07C "真机测试后恢复本次签名 Release 覆盖安装" \
      xcrun devicectl device install app --device "$device_id" "$signed_app" --timeout 120 --json-output "$artifact_dir/device-final-install.json" || local_failed=1
    run_step D07D "真机测试后恢复版本回读" readback_device_app "$artifact_dir/device-final-app-readback.json" || local_failed=1
    launch_device_app_with_lock_triage D07E "真机测试后恢复启动与锁屏分诊" "$artifact_dir/device-final-launch.json" "$artifact_dir/device-final-launch-lock-state.json" || local_failed=1
    run_step D08A "真机测试后活动 App Group 只读备份" copy_device_store post-tests || local_failed=1
    run_step D08B "真机测试后全库 25 表 WAL 完整性与计数" audit_device_store post-tests || local_failed=1
    run_step D08C "安装前到测试后全库 25 表与原图守恒" compare_device_counts pre-install post-tests || local_failed=1
  else
    record_not_run D07 NOT_RUN "安装前置门未通过，未运行真机 XCTest" "依赖 D03–D06"
    record_not_run D08 NOT_RUN "真机 XCTest 未执行" "依赖 D07"
  fi

  manual_copy="$report_dir/真机人工测试清单.md"
  cp "$repo_root/docs/X-Fit_真机人工测试清单.md" "$manual_copy"
  record_not_run D09 BLOCKED_HUMAN "真机人工体验与系统权限清单" "$manual_copy"
  return "$local_failed"
}

record_unreached_device_steps() {
  local reason="$1"
  record_not_run D04 NOT_RUN "签名、entitlements 与版本回读" "$reason"
  record_not_run D05A NOT_RUN "覆盖安装" "$reason"
  record_not_run D05B NOT_RUN "已装版本与显示名回读" "$reason"
  record_not_run D05C NOT_RUN "真机启动与锁屏分诊" "$reason"
  record_not_run D06 NOT_RUN "安装后活动数据与守恒" "$reason"
  record_not_run D07 NOT_RUN "真机全量单元/UI 测试" "$reason"
  record_not_run D08 NOT_RUN "真机测试后活动数据与守恒" "$reason"
  record_not_run D09 BLOCKED_HUMAN "真机人工体验与系统权限清单" "$repo_root/docs/X-Fit_真机人工测试清单.md"
}

write_summary() {
  summary="$report_dir/summary.md"
  {
    echo "# X-Fit 阶段测试摘要"
    echo
    echo "- Run ID：\`$run_id\`"
    echo "- 模式：\`$mode\`"
    echo "- 时间：\`$(date '+%Y-%m-%d %H:%M:%S %z')\`"
    echo "- 仓库：\`$repo_root\`"
    echo "- Xcode 工程：\`$xcode_project\`"
    echo "- Git：\`$(git branch --show-current 2>/dev/null || true) / $(git rev-parse --short HEAD 2>/dev/null || true)\`"
    echo "- Artifacts：\`$artifact_dir\`"
    echo
    echo "| Gate | 状态 | 检查 | 证据/说明 |"
    echo "|---|---|---|---|"
    while IFS=$'\t' read -r step_id status label evidence; do
      echo "| $step_id | $status | $label | \`$evidence\` |"
    done < "$result_rows"
    echo
    echo "## 判定边界"
    echo
    echo "- 任一 FAIL 均阻断 GO。"
    echo "- 真机必测项 NOT_RUN、BLOCKED_ENV 或 BLOCKED_HUMAN 时，阶段只能是 PARTIAL/BLOCKED。"
    echo "- 构建、Simulator、覆盖安装、真机 XCTest、活动数据库回读和真人验收不得互相替代。"
  } > "$summary"
  echo "摘要：$summary"
}

dry_run() {
  cat <<'PLAN'
N01 git diff --check
N02 Xcode 工程/Scheme
N03 后端全量测试
N04 Simulator 构建
N05 Simulator 全量单元测试
N06 Simulator 全量 UI 测试
N07 通用 iPhoneOS Release 无签名构建
D00 真机在线门
D01-D02 安装前活动 App Group 备份、quick_check、全库 25 表 WAL 计数
D03-D04 签名 Release 构建、entitlements 与版本
D05A/D05B/D05C 显式授权后覆盖安装、已装版本回读、启动与锁屏分诊
D06A-D06C 安装后备份与安装前后全库 25 表及餐食原图守恒
D07-D08 显式授权后真机单元/UI、恢复正式包与测试后全库 25 表守恒
D09 真人体验、权限、锁屏、真实键盘、动态字体、VoiceOver 清单
PLAN
}

case "$mode" in
  help|-h|--help)
    usage
    exit 0
    ;;
  dry-run)
    dry_run
    exit 0
    ;;
  non-device|device|all)
    ;;
  *)
    usage >&2
    exit 64
    ;;
esac

mkdir -p "$artifact_dir" "$report_dir" "$derived_path"
trap cleanup_tmp_derived EXIT
: > "$result_rows"
cd "$repo_root"

overall=0
if [[ "$mode" == "non-device" || "$mode" == "all" ]]; then
  non_device_suite || overall=1
fi

if [[ "$mode" == "device" ]]; then
  device_suite || overall=1
elif [[ "$mode" == "all" ]]; then
  if (( overall == 0 )); then
    device_suite || overall=1
  else
    record_not_run D00 NOT_RUN "非真机 Gate 失败，未进入真机阶段" "-"
  fi
fi

write_summary
prune_passing_xcresults
exit "$overall"
