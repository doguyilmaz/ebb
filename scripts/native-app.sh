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
direct_release="${EBB_NATIVE_RELEASE:-0}"
include_tools="${EBB_NATIVE_INCLUDE_TOOLS:-0}"
case "$include_tools:$direct_release" in
  0:*|1:1) ;;
  *) echo "EBB_NATIVE_INCLUDE_TOOLS requires a distribution build." >&2; exit 2 ;;
esac
case "$direct_release" in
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
if [[ "$direct_release" == 1 || -n "$universal_helper" ]]; then
  if [[ $# -ne 2 || "$variant" != default || "${EBB_NATIVE_PREPARE_ONLY:-0}" != 0 ]]; then
    echo "Distribution packaging requires a version, build number and the default app variant." >&2
    exit 2
  fi
fi
if [[ "$direct_release" == 1 ]]; then
  if [[ -n "$universal_helper" ]]; then
    echo "EBB_NATIVE_RELEASE builds a single-architecture helper and cannot use EBB_NATIVE_UNIVERSAL_HELPER." >&2
    exit 2
  fi
  release_arch="${EBB_NATIVE_RELEASE_ARCH:-arm64}"
  case "$release_arch" in
    arm64) go_arch=arm64 ;;
    x86_64) go_arch=amd64 ;;
    *) echo "EBB_NATIVE_RELEASE_ARCH must be arm64 or x86_64." >&2; exit 2 ;;
  esac
  swift_args+=(--arch "$release_arch" -Xswiftc -Osize -Xlinker -rpath -Xlinker @executable_path/../Frameworks)
  suffix="$release_arch"
  if [[ "$include_tools" == 1 ]]; then suffix+="-tools"; fi
  app="$root/dist/native-release/$version-$build-$suffix/ebb.app"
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
if [[ "$direct_release" == 1 || -n "$universal_helper" ]]; then
  # Strip only the staged executable, before signing. Keep SwiftPM's symbols
  # and dSYM intact for diagnostics and local profiling.
  xcrun strip -x "$staged_app/Contents/MacOS/EbbDesktop"
fi
# Homebrew links the bundled helper as a command. App-only builds use the private socket engine.
helper="$staged_app/Contents/Helpers/ebb"
module="$(go list -m)"
helper_target=./cmd/ebb-desktop
helper_flags=(-tags ebb_desktop -trimpath -ldflags "-s -w -X main.version=$version")
if [[ "$include_tools" == 1 || -n "$universal_helper" ]]; then
  helper_target=./cmd/ebb
  helper_flags=(-tags ebb_native,nethttpomithttp2 -trimpath -ldflags "-s -w -X $module/internal/cli.Version=$version")
fi
build_helper() {
  GOOS=darwin GOARCH="$1" CGO_ENABLED=1 \
    MACOSX_DEPLOYMENT_TARGET=12.0 \
    CGO_CFLAGS="${CGO_CFLAGS:--O2 -g} -mmacosx-version-min=12.0" \
    CGO_LDFLAGS="${CGO_LDFLAGS:--O2 -g} -mmacosx-version-min=12.0" \
    go build "${helper_flags[@]}" -o "$2" "$helper_target"
}
if [[ -n "$universal_helper" ]]; then
  lipo "$staged_app/Contents/MacOS/EbbDesktop" -verify_arch arm64 x86_64
  build_helper arm64 "$stage_dir/arm64"
  build_helper amd64 "$stage_dir/amd64"
  lipo -create "$stage_dir/arm64" "$stage_dir/amd64" -output "$helper"
  lipo "$helper" -verify_arch arm64 x86_64
elif [[ "$direct_release" == 1 ]]; then
  build_helper "$go_arch" "$helper"
  for binary in "$staged_app/Contents/MacOS/EbbDesktop" "$staged_app/Contents/Helpers/ebb"; do
    if [[ "$(lipo -archs "$binary")" != "$release_arch" ]]; then
      echo "Expected a $release_arch-only binary at $binary." >&2
      exit 1
    fi
  done
else
  build_helper "$(go env GOARCH)" "$helper"
fi
sed -e "s/__VERSION__/$version/g" -e "s/__BUILD__/$build/g" packaging/NativeInfo.plist > "$staged_app/Contents/Info.plist"
if [[ "$direct_release" == 1 ]]; then
  bash scripts/embed-sparkle.sh "$swift_bin/Sparkle.framework" "$staged_app/Contents" "$release_arch" "${sign_args[@]}"
  plist="$staged_app/Contents/Info.plist"
  plutil -insert SUFeedURL -string "https://$module/releases/latest/download/ebb-macos-$release_arch.xml" "$plist"
  plutil -insert SUPublicEDKey -string "$(cat packaging/SparklePublicKey)" "$plist"
  plutil -insert SURequireSignedFeed -bool true "$plist"
  plutil -insert SURequireFeedBundleIdentifier -bool true "$plist"
  plutil -insert SUVerifyUpdateBeforeExtraction -bool true "$plist"
  plutil -insert SUEnableAutomaticChecks -bool true "$plist"
  plutil -insert SUScheduledCheckInterval -integer 3600 "$plist"
  plutil -insert SUAllowsAutomaticUpdates -bool false "$plist"
fi
if [[ "$include_tools" == 0 && -z "$universal_helper" ]]; then
  plutil -insert EbbToolsURL -string "https://$module/releases/latest" "$staged_app/Contents/Info.plist"
  plutil -insert EbbDesktopEngine -bool true "$staged_app/Contents/Info.plist"
fi
# Let macOS apply the icon mask once, including in Finder's small list rows.
# The Spectrum artwork occupies 824 of 1024 px, so the layer fills the plate at 1.25x.
sdk_version="$(xcrun --sdk macosx --show-sdk-version)"
if (( ${sdk_version%%.*} >= 26 )) && xcrun --find actool >/dev/null 2>&1; then
  mkdir -p "$stage_dir/AppIcon.icon/Assets"
  cp packaging/AppIcon.json "$stage_dir/AppIcon.icon/icon.json"
  cp assets/brand/icon-spectrum-1024.png "$stage_dir/AppIcon.icon/Assets/ebb.png"
  xcrun actool "$stage_dir/AppIcon.icon" --platform macosx --target-device mac \
    --minimum-deployment-target "$(plutil -extract LSMinimumSystemVersion raw "$staged_app/Contents/Info.plist")" \
    --app-icon AppIcon --compile "$staged_app/Contents/Resources" \
    --output-partial-info-plist "$stage_dir/icon.plist" --output-format human-readable-text
  test -s "$staged_app/Contents/Resources/Assets.car"
  plutil -insert CFBundleIconName -string AppIcon "$staged_app/Contents/Info.plist"
else
  cp assets/brand/ebb-spectrum.icns "$staged_app/Contents/Resources/AppIcon.icns"
fi
# Keep local development builds separate from the installed release.
if [[ "$variant" == default && "$direct_release" == 0 && -z "$universal_helper" ]]; then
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
