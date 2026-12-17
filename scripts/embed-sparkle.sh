#!/usr/bin/env bash
# Embed only the requested slice and sign nested code before the outer app.
set -euo pipefail
source_framework=$1
contents=$2
arch=$3
shift 3
framework="$contents/Frameworks/Sparkle.framework"
mkdir -p "$contents/Frameworks"
ditto --arch "$arch" "$source_framework" "$framework"
version="$framework/Versions/B"
for part in Headers PrivateHeaders Modules; do
  rm -rf "$framework/$part" "$version/$part"
done
for item in "$version/Autoupdate" "$version/Updater.app" "$version"/XPCServices/*.xpc "$framework"; do
  codesign "$@" "$item"
done
