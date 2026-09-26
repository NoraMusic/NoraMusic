#!/bin/sh
# Compile the mobile Flutter app and install it on a connected Android device.
#
# Usage: tools/install_mobile.sh [serial]
#   serial  target device as shown by `adb devices`; required only when more
#           than one device is connected.
set -eu

package=top.mynora.noramusic

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
apk="$root/mobile/build/app/outputs/flutter-apk/app-release.apk"

resolve_serial() {
	if [ $# -ge 1 ] && [ -n "$1" ]; then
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

serial=$(resolve_serial "$@")

cd "$root/mobile"
flutter build apk --release

[ -f "$apk" ] || {
	echo "build reported success but $apk is missing" >&2
	exit 1
}

adb -s "$serial" install -r "$apk"
adb -s "$serial" shell monkey -p "$package" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
echo "installed and launched $package on $serial"
