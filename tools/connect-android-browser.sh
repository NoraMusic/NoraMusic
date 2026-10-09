#!/usr/bin/env bash

set -euo pipefail

DEFAULT_PACKAGE="top.mynora.noramusic"
DEFAULT_PORT="0"
DEFAULT_INTERVAL="500"
DEFAULT_MAX_WIDTH="430"

serial=""
package_name="$DEFAULT_PACKAGE"
port="$DEFAULT_PORT"
interval="$DEFAULT_INTERVAL"
max_width="$DEFAULT_MAX_WIDTH"
proof_dir=""
launch_app=false

usage() {
  cat <<'EOF'
用法：
  ./tools/connect-android-browser.sh [选项]

作用：
  选择一个 ADB 在线设备（真机或模拟器），并将手机当前画面镜像到本地浏览器。
  默认不会启动或切换应用。服务启动后会打印类似 http://127.0.0.1:63082/ 的地址；
  保持终端运行即可持续使用。

选项：
  --serial <设备序列号>     指定真机或模拟器；只有一台在线设备时可省略
  --package <应用包名>      默认 top.mynora.noramusic，用于镜像服务的应用诊断
  --port <端口>             默认 0，由系统选择空闲端口
  --interval <毫秒>         截图刷新间隔，默认 500
  --max-width <像素>        浏览器中的最大画面宽度，默认 430
  --proof-dir <目录>        保存截图、日志和页面快照的证据目录
  --launch                  启动指定应用后再开始镜像
  --no-launch               不自动启动应用（默认行为）
  -h, --help                显示帮助

示例：
  ./tools/connect-android-browser.sh
  ./tools/connect-android-browser.sh --serial 10AE9J2E5Q000FJ
  ./tools/connect-android-browser.sh --serial emulator-5554
  ./tools/connect-android-browser.sh --launch --proof-dir /tmp/noramusic-proof
EOF
}

fail() {
  printf '错误：%s\n' "$*" >&2
  exit 1
}

require_value() {
  local option="$1"
  local value="${2:-}"
  [[ -n "$value" ]] || fail "$option 需要参数"
}

while (($# > 0)); do
  case "$1" in
    --serial)
      require_value "$1" "${2:-}"
      serial="$2"
      shift 2
      ;;
    --package)
      require_value "$1" "${2:-}"
      package_name="$2"
      shift 2
      ;;
    --port)
      require_value "$1" "${2:-}"
      port="$2"
      shift 2
      ;;
    --interval)
      require_value "$1" "${2:-}"
      interval="$2"
      shift 2
      ;;
    --max-width)
      require_value "$1" "${2:-}"
      max_width="$2"
      shift 2
      ;;
    --proof-dir)
      require_value "$1" "${2:-}"
      proof_dir="$2"
      shift 2
      ;;
    --launch)
      launch_app=true
      shift
      ;;
    --no-launch)
      launch_app=false
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      fail "未知参数 $1；使用 --help 查看说明"
      ;;
  esac
done

command -v adb >/dev/null 2>&1 || fail "未找到 adb，请先安装 Android SDK Platform-Tools 并加入 PATH"
command -v node >/dev/null 2>&1 || fail "未找到 node，请先安装 Node.js"

if [[ -z "$serial" ]]; then
  devices=()
  while IFS=$'\t' read -r device state; do
    [[ "$state" == "device" ]] && devices+=("$device")
  done < <(adb devices | tail -n +2)

  case "${#devices[@]}" in
    0) fail "没有在线 Android 设备；请连接手机并启用 USB 调试，或启动模拟器" ;;
    1) serial="${devices[0]}" ;;
    *)
      printf '检测到多台在线设备：\n' >&2
      printf '  %s\n' "${devices[@]}" >&2
      fail "请使用 --serial 指定目标设备"
      ;;
  esac
fi

device_state="$(adb -s "$serial" get-state 2>/dev/null || true)"
[[ "$device_state" == "device" ]] || fail "设备 $serial 当前不可用，状态：${device_state:-unknown}"

root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
mirror_script="${ANDROID_EMULATOR_BROWSER_SCRIPT:-}"
if [[ -z "$mirror_script" ]]; then
  candidates=(
    "$root/skills/android-emulator-browser/scripts/serve-android-emulator.mjs"
    "${CODEX_HOME:-$HOME/.codex}/skills/android-emulator-browser/scripts/serve-android-emulator.mjs"
    "$HOME/.codex/skills/android-emulator-browser/scripts/serve-android-emulator.mjs"
  )
  for candidate in "${candidates[@]}"; do
    if [[ -f "$candidate" ]]; then
      mirror_script="$candidate"
      break
    fi
  done
fi
[[ -f "$mirror_script" ]] || fail "未找到 Android 镜像服务脚本；可通过 ANDROID_EMULATOR_BROWSER_SCRIPT 指定 serve-android-emulator.mjs"

model="$(adb -s "$serial" shell getprop ro.product.model | tr -d '\r')"
android_version="$(adb -s "$serial" shell getprop ro.build.version.release | tr -d '\r')"

if [[ "$launch_app" == true ]]; then
  if ! adb -s "$serial" shell pm path "$package_name" >/dev/null 2>&1; then
    printf '错误：设备上未安装 %s；请先构建并安装应用，或通过 --package 指定其他包名\n' "$package_name" >&2
    exit 1
  fi
  adb -s "$serial" shell monkey -p "$package_name" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 \
    || fail "无法启动 $package_name"
fi

printf '设备：%s | %s | Android %s\n' "$serial" "${model:-unknown}" "${android_version:-unknown}"
printf '应用：%s%s\n' "$package_name" "$([[ "$launch_app" == true ]] && printf '（已启动）' || printf '（保持当前画面）')"
printf '停止镜像：在本终端按 Ctrl+C\n\n'

args=(
  --serial "$serial"
  --package "$package_name"
  --port "$port"
  --interval "$interval"
  --max-width "$max_width"
)
if [[ -n "$proof_dir" ]]; then
  mkdir -p "$proof_dir"
  args+=(--proof-dir "$proof_dir")
fi

exec node "$mirror_script" "${args[@]}"
