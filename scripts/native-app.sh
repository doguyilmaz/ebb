#!/usr/bin/env bash
# Builds a local SwiftUI app beside the existing web-window app. Does not install it.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
version="${1:-0.8.31}"
build="${2:-${BUILD_NUMBER:-$(git rev-list --count HEAD)}}"
if [[ ! "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  echo "version must be MAJOR.MINOR.PATCH: $version" >&2
  exit 2
fi
if [[ ! "$build" =~ ^[0-9]+$ ]]; then
  echo "build number must be an integer: $build" >&2
  exit 2
fi
swift_args=(--package-path macos -c release)
if [[ -n "${EBB_NATIVE_BUILD_JOBS:-}" ]]; then
  if [[ ! "$EBB_NATIVE_BUILD_JOBS" =~ ^[1-9][0-9]*$ ]]; then
    echo "EBB_NATIVE_BUILD_JOBS must be a positive integer" >&2
    exit 2
  fi
  swift_args+=(--jobs "$EBB_NATIVE_BUILD_JOBS")
fi
variant="${EBB_NATIVE_VARIANT:-default}"
case "$variant" in
  default) app="$root/dist/native/ebb.app" ;;
  desktop) app="$root/dist/native-web/ebb Desktop.app" ;;
  craft) app="$root/dist/native-craft/ebb Native.app" ;;
  studio) app="$root/dist/native-studio/ebb Studio.app" ;;
  preview) app="$root/dist/native-preview/ebb Preview.app" ;;
  refined) app="$root/dist/native-refined/ebb Refined.app" ;;
  *) echo "unknown native variant: $variant" >&2; exit 2 ;;
esac
require_closed_target() {
  local running running_processes
  if ! running_processes="$(ps -axo comm=)"; then
    echo "Could not verify that the target bundle is closed; packaging stopped." >&2
    return 1
  fi
  while IFS= read -r running; do
    if [[ "$running" == "$app/Contents/MacOS/EbbDesktop" || "$running" == "$app/Contents/Helpers/ebb" ]]; then
      echo "Close $app and its owned helper before packaging; the running bundle was left unchanged." >&2
      return 1
    fi
  done <<< "$running_processes"
}
# Fail before spending build time/disk, then recheck before bundle writes begin.
require_closed_target
swift build "${swift_args[@]}" --product EbbDesktop
swift_bin="$(swift build "${swift_args[@]}" --show-bin-path)"
require_closed_target
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
cp "$swift_bin/EbbDesktop" "$app/Contents/MacOS/EbbDesktop"
MACOSX_DEPLOYMENT_TARGET=12.0 \
  CGO_CFLAGS="${CGO_CFLAGS:--O2 -g} -mmacosx-version-min=12.0" \
  CGO_LDFLAGS="${CGO_LDFLAGS:--O2 -g} -mmacosx-version-min=12.0" \
  go build -ldflags "-X github.com/doguyilmaz/ebb/internal/cli.Version=$version" -o "$app/Contents/Helpers/ebb" ./cmd/ebb
cp assets/brand/ebb-spectrum.icns "$app/Contents/Resources/AppIcon.icns"

sed -e "s/__VERSION__/$version/g" -e "s/__BUILD__/$build/g" packaging/NativeInfo.plist > "$app/Contents/Info.plist"
if [[ "$variant" == desktop ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.webui "$app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Desktop' "$app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Desktop' "$app/Contents/Info.plist"
fi
if [[ "$variant" == craft ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.craft "$app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Native' "$app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Native' "$app/Contents/Info.plist"
fi
if [[ "$variant" == studio ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.studio "$app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Studio' "$app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Studio' "$app/Contents/Info.plist"
fi
if [[ "$variant" == preview ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.preview "$app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Preview' "$app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Preview' "$app/Contents/Info.plist"
fi
if [[ "$variant" == refined ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.refined "$app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Refined' "$app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Refined' "$app/Contents/Info.plist"
fi
plutil -lint -s "$app/Contents/Info.plist"
codesign --force --sign - "$app/Contents/Helpers/ebb"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
echo "Built $app ($version, build $build)"
