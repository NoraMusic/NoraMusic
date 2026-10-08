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
sqlite_cache="$root/mobile/.native_cache/sqlite3"
sqlite_hook_cache="$root/mobile/.dart_tool/hooks_runner/shared/sqlite3/build"

restore_sqlite_cache() {
	[ -d "$sqlite_cache" ] || return 0
	mkdir -p "$sqlite_hook_cache"
	for cached in "$sqlite_cache"/download-*; do
		[ -d "$cached" ] || continue
		cache_name=$(basename "$cached")
		mkdir -p "$sqlite_hook_cache/$cache_name"
		for library in libsqlite3.so libsqlite3.dylib; do
			[ -f "$cached/$library" ] || continue
			cp -p "$cached/$library" "$sqlite_hook_cache/$cache_name/$library"
		done
	done
}

save_sqlite_cache() {
	[ -d "$sqlite_hook_cache" ] || return 0
	mkdir -p "$sqlite_cache"
	for generated in "$sqlite_hook_cache"/download-*; do
		[ -d "$generated" ] || continue
		cache_name=$(basename "$generated")
		mkdir -p "$sqlite_cache/$cache_name"
		for library in libsqlite3.so libsqlite3.dylib; do
			[ -f "$generated/$library" ] || continue
			cp -p "$generated/$library" "$sqlite_cache/$cache_name/$library"
		done
	done
}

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

# Build only the ABI needed by the connected device. A full APK build asks
# package:sqlite3 to prepare native assets for every Android ABI, which can
# require a network download even when the device ABI is already cached.
target_platform=${FLUTTER_TARGET_PLATFORM:-android-arm64}
device_abi=$(adb -s "$serial" shell getprop ro.product.cpu.abi 2>/dev/null | tr -d '\r' || true)
case "$device_abi" in
	arm64-v8a) target_platform=android-arm64 ;;
	armeabi-v7a) target_platform=android-arm ;;
	x86_64) target_platform=android-x64 ;;
	x86) target_platform=android-x86 ;;
esac

restore_sqlite_cache
cd "$root/mobile"
flutter build apk --release --target-platform "$target_platform"
save_sqlite_cache

[ -f "$apk" ] || {
	echo "build reported success but $apk is missing" >&2
	exit 1
}

adb -s "$serial" install -r "$apk"
adb -s "$serial" shell monkey -p "$package" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
echo "installed and launched $package on $serial"
