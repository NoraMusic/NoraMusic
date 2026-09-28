#!/bin/sh
# Install an already built release APK on a connected Android device.
#
# Usage: tools/install_apk.sh [serial] [apk]
#   serial  target device as shown by `adb devices`; required only when more
#           than one device is connected. Use "" to skip.
#   apk     path to the apk, defaults to mobile/build/app/outputs/flutter-apk/app-release.apk
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
apk="${2:-$root/mobile/build/app/outputs/flutter-apk/app-release.apk}"

resolve_serial() {
	if [ -n "${1:-}" ]; then
		printf '%s\n' "$1"
		return 0
	fi
	set -- $(adb devices | awk 'NR > 1 && $2 == "device" { print $1 }')
	if [ $# -eq 0 ]; then
		echo "no Android device available; connect one and check 'adb devices'" >&2
		exit 1
	fi
	if [ $# -gt 1 ]; then
		echo "multiple devices connected ($*), pass the serial explicitly" >&2
		exit 1
	fi
	printf '%s\n' "$1"
}

[ -f "$apk" ] || {
	echo "apk not found: $apk (build it with 'tools/install_mobile.sh')" >&2
	exit 1
}
apk=$(CDPATH= cd -- "$(dirname -- "$apk")" && pwd)/$(basename -- "$apk")

serial=$(resolve_serial "${1:-}")

echo "installing $apk on $serial"
adb -s "$serial" install -r "$apk"
