#!/usr/bin/env bash
# Build and verify a Developer ID signed, single-architecture ebb DMG.
#
#   scripts/packaging/make-dmg.sh [--arch arm64|x86_64] path/to/ebb.app [output.dmg]
#
# The default output is ebb-<version>-<build>-macos-<arch>.dmg next to the app.
# Notarize and staple the resulting image before distribution.
#
# EBB_NATIVE_SIGN_IDENTITY selects the Developer ID identity. By default the
# script looks for an identity that matches the app's team.
set -euo pipefail

usage() {
  echo "Usage: $0 [--arch arm64|x86_64] path/to/ebb.app [output.dmg]" >&2
  exit 2
}
arch=arm64
if [[ ${1:-} == --arch ]]; then
  case "${2:-}" in
    arm64|x86_64) arch=$2 ;;
    *) usage ;;
  esac
  shift 2
fi
[[ $# -ge 1 && $# -le 2 && -d "$1" ]] || usage
app="$(cd "$1" && pwd -P)"
plist="$app/Contents/Info.plist"
version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
build="$(plutil -extract CFBundleVersion raw "$plist")"
fail() { echo "error: $*" >&2; exit 1; }
[[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ && "$build" =~ ^[0-9]+$ ]] \
  || fail "expected a SemVer app version and an integer build number"
out="${2:-$(dirname "$app")/ebb-$version-$build-macos-$arch.dmg}"
[[ "$out" == *.dmg && ! -e "$out" && ! -L "$out" ]] || fail "choose a new .dmg output path"

codesign --verify --deep --strict --all-architectures "$app"
for binary in "$app/Contents/MacOS/EbbDesktop" "$app/Contents/Helpers/ebb"; do
  lipo "$binary" -verify_arch "$arch" || fail "$binary lacks $arch"
done
app_signature="$(codesign -dvv --arch "$arch" "$app" 2>&1)"
team="$(awk -F= '/^TeamIdentifier=/ {print $2}' <<< "$app_signature")"
[[ "$team" =~ ^[A-Z0-9]{10}$ ]] || fail "the app must have a Developer ID team"
for binary in "$app/Contents/MacOS/EbbDesktop" "$app/Contents/Helpers/ebb"; do
  signature="$(codesign -dvv --arch "$arch" "$binary" 2>&1)"
  [[ "$signature" == *"Authority=Developer ID Application:"* && "$signature" == *"TeamIdentifier=$team"* &&
     "$signature" == *"(runtime)"* && "$signature" == *"Timestamp="* ]] \
    || fail "$binary needs a Developer ID signature, hardened runtime and a secure timestamp"
done

identity="${EBB_NATIVE_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identity="$(security find-identity -v -p codesigning | awk -v team="($team)" \
    '/Developer ID Application:/ && index($0, team) && !found {print $2; found=1}')"
  [[ -n "$identity" ]] || fail "no Developer ID Application identity for team $team"
fi

work="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/ebb-dmg.XXXXXX")" && pwd -P)"
mnt=""
mount_line() { mount | grep -F -- " on $mnt (" || true; }
cleanup() {
  if [[ -n "$mnt" ]] && [[ -n "$(mount_line)" ]]; then
    hdiutil detach "$mnt" -force >/dev/null 2>&1 || true
  fi
  # Never rm -rf through a still-mounted volume.
  if [[ -n "$mnt" ]] && [[ -n "$(mount_line)" ]]; then
    echo "warning: $mnt still mounted; leaving $work" >&2
    return
  fi
  rm -rf "$work"
}
trap cleanup EXIT

stage="$work/stage"
mkdir -p "$stage"
# Extract the signed slices into staging. Never modify the universal input.
ditto --arch "$arch" "$app" "$stage/ebb.app"
for binary in "$stage/ebb.app/Contents/MacOS/EbbDesktop" "$stage/ebb.app/Contents/Helpers/ebb"; do
  [[ "$(lipo -archs "$binary")" == "$arch" ]] || fail "$binary must be $arch only"
done
codesign --verify --deep --strict "$stage/ebb.app"
ln -s /Applications "$stage/Applications"

tmp_dmg="$work/ebb.dmg"
hdiutil create -quiet -volname ebb -srcfolder "$stage" \
  -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$tmp_dmg"

codesign --force --timestamp --sign "$identity" "$tmp_dmg"
codesign --verify --strict "$tmp_dmg"
signature="$(codesign -dvv "$tmp_dmg" 2>&1)"
[[ "$signature" == *"Authority=Developer ID Application:"* && "$signature" == *"TeamIdentifier=$team"* &&
   "$signature" == *"Timestamp="* ]] || fail "the DMG must be signed by the app's Developer ID team"

mnt="$work/mnt"
mkdir -p "$mnt"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mnt" "$tmp_dmg" >/dev/null

[[ "$(mount_line)" == *"read-only"* ]] || fail "image not mounted read-only"
[[ -d "$mnt/ebb.app" ]] || fail "ebb.app missing"
[[ -L "$mnt/Applications" && "$(readlink "$mnt/Applications")" == "/Applications" ]] \
  || fail "Applications alias missing or wrong"
extra="$(ls -A "$mnt" | grep -vxE 'ebb.app|Applications|\.fseventsd|\.Trashes|\.DS_Store|\.VolumeIcon\.icns' || true)"
[[ -z "$extra" ]] || fail "unexpected entries: $extra"
touch "$mnt/.probe" 2>/dev/null && fail "mounted volume is writable" || true

# Simulate a user drag-install into a scratch "Applications".
install_dir="$work/install"
mkdir -p "$install_dir"
ditto "$mnt/ebb.app" "$install_dir/ebb.app"
codesign --verify --deep --strict "$install_dir/ebb.app" \
  || fail "copied bundle signature invalid"
diff -rq "$stage/ebb.app" "$install_dir/ebb.app" >/dev/null || fail "copied bundle differs from staged app"

hdiutil detach "$mnt" >/dev/null
mnt=""

mkdir -p "$(dirname "$out")"
mv -n "$tmp_dmg" "$out"
[[ ! -e "$tmp_dmg" ]] || fail "the output path already exists"
shasum -a 256 "$out"
echo "dmg: $out"
