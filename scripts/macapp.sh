#!/usr/bin/env bash
# Build the native app alongside the universal web CLI. Its helper is
# compiled from the same source without the standalone browser assets.
#   scripts/macapp.sh VERSION BINARY [local] [BUILD_NUMBER]
# The app is signed ad hoc: the tapster hub signs it with the Developer ID,
# notarizes and staples it when it publishes a release. local signs with the
# Developer ID in your keychain instead, to try the app as people get it.
set -euo pipefail
version=${1#v}
version=${version%%-*}
bin=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
mode=${3:-}
build=${4:-${BUILD_NUMBER:-}}
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/dist/macapp/ebb.app"

if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
	echo "version must be MAJOR.MINOR.PATCH: $version" >&2
	exit 2
fi
if [[ -z "$build" ]]; then
	IFS=. read -r major minor patch <<<"$version"
	if ((10#$major > 999 || 10#$minor > 999 || 10#$patch > 999)); then
		echo "pass BUILD_NUMBER for version components above 999" >&2
		exit 2
	fi
	build=$((10#$major * 1000000 + 10#$minor * 1000 + 10#$patch))
fi
if [[ ! "$build" =~ ^[0-9]+$ ]]; then
	echo "build number must be an integer: $build" >&2
	exit 2
fi
case $mode in
"") identity=- ;;
local) identity="Developer ID Application" ;;
*)
	echo "unknown mode $mode" >&2
	exit 2
	;;
esac

EBB_NATIVE_UNIVERSAL_HELPER="$bin" EBB_NATIVE_SIGN_IDENTITY="$identity" "$root/scripts/native-app.sh" "$version" "$build"
release="$root/dist/native-release/$version-$build/ebb.app"
if [[ "$(plutil -extract CFBundleIdentifier raw "$release/Contents/Info.plist")" != com.doguyilmaz.ebb || ! -x "$release/Contents/Helpers/ebb" ]]; then
	echo "Unexpected ebb release identity or missing CLI helper." >&2
	exit 1
fi
rm -rf "$out"
mkdir -p "${out%/*}"
ditto "$release" "$out"
codesign --verify --strict --deep "$out"
