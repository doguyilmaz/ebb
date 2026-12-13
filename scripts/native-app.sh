#!/usr/bin/env bash
# Builds a native SwiftUI app. Does not install it.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
version="${1:-0.8.40}"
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
if [[ -n "${EBB_NATIVE_BUILD_PATH:-}" ]]; then
  if [[ "$EBB_NATIVE_BUILD_PATH" != /* ]]; then
    echo "EBB_NATIVE_BUILD_PATH must be an absolute path" >&2
    exit 2
  fi
  swift_args+=(--scratch-path "$EBB_NATIVE_BUILD_PATH")
fi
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
case "${EBB_NATIVE_PREPARE_ONLY:-0}" in
  0) ;;
  1) app="${app%/*}/Prepared/$version-$build/${app##*/}" ;;
  *) echo "EBB_NATIVE_PREPARE_ONLY must be 0 or 1" >&2; exit 2 ;;
esac
universal_helper="${EBB_NATIVE_UNIVERSAL_HELPER:-}"
arm_release="${EBB_NATIVE_RELEASE:-0}"
case "$arm_release" in
  0|1) ;;
  *) echo "EBB_NATIVE_RELEASE must be 0 or 1." >&2; exit 2 ;;
esac
signing_identity="${EBB_NATIVE_SIGN_IDENTITY:--}"
sign_args=(--force --sign "$signing_identity")
if [[ "$signing_identity" != "-" ]]; then
  sign_args+=(--options runtime --timestamp)
fi
if [[ -n "$universal_helper" ]]; then
  if [[ "$universal_helper" != /* || ! -x "$universal_helper" ]]; then
    echo "EBB_NATIVE_UNIVERSAL_HELPER must be the absolute path to a universal ebb executable." >&2
    exit 2
  fi
  lipo "$universal_helper" -verify_arch arm64 x86_64
fi
if [[ "$arm_release" == 1 || -n "$universal_helper" ]]; then
  if [[ $# -ne 2 || "$variant" != default || "${EBB_NATIVE_PREPARE_ONLY:-0}" != 0 ]]; then
    echo "Distribution packaging requires a version, build number and the default app variant." >&2
    exit 2
  fi
fi
if [[ "$arm_release" == 1 ]]; then
  if [[ -n "$universal_helper" ]]; then
    echo "EBB_NATIVE_RELEASE builds an arm64 helper and cannot use EBB_NATIVE_UNIVERSAL_HELPER." >&2
    exit 2
  fi
  swift_args+=(--arch arm64)
  app="$root/dist/native-release/$version-$build-arm64/ebb.app"
elif [[ -n "$universal_helper" ]]; then
  swift_args+=(--arch arm64 --arch x86_64)
  app="$root/dist/native-release/$version-$build/ebb.app"
fi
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
# Fail before spending build time/disk; publication rechecks before replacing the destination.
require_closed_target
mkdir -p "${app%/*}"
stage_dir="$(mktemp -d "${app%/*}/.ebb-native-stage.XXXXXX")"
staged_app="$stage_dir/${app##*/}"
keep_stage=0
cleanup() {
  if [[ "$keep_stage" == 0 ]]; then rm -rf "$stage_dir"; fi
}
trap cleanup EXIT
python3 scripts/native-publish-app.py capture --destination "$app" --manifest "$stage_dir/destination.json" >/dev/null
swift build "${swift_args[@]}" --product EbbDesktop
swift_bin="$(swift build "${swift_args[@]}" --show-bin-path)"
mkdir -p "$staged_app/Contents/MacOS" "$staged_app/Contents/Helpers" "$staged_app/Contents/Resources"
cp "$swift_bin/EbbDesktop" "$staged_app/Contents/MacOS/EbbDesktop"
if [[ -n "$universal_helper" ]]; then
  lipo "$staged_app/Contents/MacOS/EbbDesktop" -verify_arch arm64 x86_64
  cp "$universal_helper" "$staged_app/Contents/Helpers/ebb"
else
  helper_ldflags="-X github.com/doguyilmaz/ebb/internal/cli.Version=$version"
  helper_flags=(-ldflags "$helper_ldflags")
  if [[ "$arm_release" == 1 ]]; then
    export GOOS=darwin GOARCH=arm64 CGO_ENABLED=1
    helper_flags=(-trimpath -ldflags "-s -w $helper_ldflags")
  fi
  MACOSX_DEPLOYMENT_TARGET=12.0 \
    CGO_CFLAGS="${CGO_CFLAGS:--O2 -g} -mmacosx-version-min=12.0" \
    CGO_LDFLAGS="${CGO_LDFLAGS:--O2 -g} -mmacosx-version-min=12.0" \
    go build "${helper_flags[@]}" -o "$staged_app/Contents/Helpers/ebb" ./cmd/ebb
fi
if [[ "$arm_release" == 1 ]]; then
  for binary in "$staged_app/Contents/MacOS/EbbDesktop" "$staged_app/Contents/Helpers/ebb"; do
    if [[ "$(lipo -archs "$binary")" != arm64 ]]; then
      echo "Expected an arm64-only binary at $binary." >&2
      exit 1
    fi
  done
fi
cp assets/brand/ebb-spectrum.icns "$staged_app/Contents/Resources/AppIcon.icns"

sed -e "s/__VERSION__/$version/g" -e "s/__BUILD__/$build/g" packaging/NativeInfo.plist > "$staged_app/Contents/Info.plist"
# Keep local development builds separate from the installed release.
if [[ "$variant" == default && "$arm_release" == 0 && -z "$universal_helper" ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop "$staged_app/Contents/Info.plist"
fi
if [[ "$variant" == desktop ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.webui "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Desktop' "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Desktop' "$staged_app/Contents/Info.plist"
fi
if [[ "$variant" == craft ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.craft "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Native' "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Native' "$staged_app/Contents/Info.plist"
fi
if [[ "$variant" == studio ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.studio "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Studio' "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Studio' "$staged_app/Contents/Info.plist"
fi
if [[ "$variant" == preview ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.preview "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Preview' "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Preview' "$staged_app/Contents/Info.plist"
fi
if [[ "$variant" == refined ]]; then
  plutil -replace CFBundleIdentifier -string com.doguyilmaz.ebb.desktop.refined "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'ebb Refined' "$staged_app/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string 'ebb Refined' "$staged_app/Contents/Info.plist"
fi
plutil -lint -s "$staged_app/Contents/Info.plist"
codesign "${sign_args[@]}" "$staged_app/Contents/Helpers/ebb"
codesign "${sign_args[@]}" "$staged_app"
codesign --verify --strict --deep "$staged_app"
if ! python3 scripts/native-publish-app.py publish --source "$staged_app" --destination "$app" --manifest "$stage_dir/destination.json"; then
  keep_stage=1
  echo "Publication stopped. Staging retained for inspection at $stage_dir" >&2
  exit 1
fi
if [[ "${EBB_NATIVE_PREPARE_ONLY:-0}" == 1 ]]; then
  echo "Prepared $app ($version, build $build); the normal target was left unchanged"
else
  echo "Built $app ($version, build $build)"
fi
