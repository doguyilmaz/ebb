#!/usr/bin/env bash
# Build the native app alongside the matching web CLI. Its helper is
# compiled from the same source without the standalone browser assets.
#   scripts/macapp.sh VERSION BINARY GOARCH [local] [BUILD_NUMBER]
# The app is signed ad hoc: the tapster hub signs it with the Developer ID,
# notarizes and staples it when it publishes a release. local signs with the
# Developer ID in your keychain instead, to try the app as people get it.
set -euo pipefail
version=${1#v}
version=${version%%-*}
bin=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
case "${3:-}" in
arm64) arch=arm64 ;;
amd64) arch=x86_64 ;;
*) echo "expected arm64 or amd64" >&2; exit 2 ;;
esac
if [[ ! -x "$bin" || "$(lipo -archs "$bin")" != "$arch" ]]; then
    echo "Expected a $arch standalone CLI." >&2
    exit 1
fi
mode=${4:-}
build=${5:-${BUILD_NUMBER:-}}
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/dist/macapp/$3/ebb.app"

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

export EBB_NATIVE_BUILD_PATH="${EBB_NATIVE_BUILD_PATH:-$root/macos/.build}/release-$arch"
EBB_NATIVE_RELEASE=1 EBB_NATIVE_RELEASE_ARCH="$arch" EBB_NATIVE_INCLUDE_TOOLS=1 EBB_NATIVE_SIGN_IDENTITY="$identity" \
  "$root/scripts/native-app.sh" "$version" "$build"
release="$root/dist/native-release/$version-$build-$arch-tools/ebb.app"
if [[ "$(plutil -extract CFBundleIdentifier raw "$release/Contents/Info.plist")" != com.doguyilmaz.ebb || ! -x "$release/Contents/Helpers/ebb" ]]; then
	echo "Unexpected ebb release identity or missing CLI helper." >&2
	exit 1
fi
rm -rf "$out"
mkdir -p "${out%/*}"
ditto "$release" "$out"
codesign --verify --strict --deep "$out"
