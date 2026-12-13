#!/usr/bin/env bash
# Uses a fresh fake home. The installed ebb and real home are never used.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
swift_args=(--package-path macos -c release)
if [[ -n "${EBB_NATIVE_BUILD_PATH:-}" ]]; then
  swift_args+=(--scratch-path "$EBB_NATIVE_BUILD_PATH")
fi
if [[ -n "${EBB_NATIVE_BUILD_JOBS:-}" ]]; then
  if [[ ! "$EBB_NATIVE_BUILD_JOBS" =~ ^[1-9][0-9]*$ ]]; then
    echo "EBB_NATIVE_BUILD_JOBS must be a positive integer" >&2
    exit 2
  fi
  swift_args+=(--jobs "$EBB_NATIVE_BUILD_JOBS")
fi
swift build "${swift_args[@]}" --product EbbNativeSmoke
swift_bin="$(swift build "${swift_args[@]}" --show-bin-path)"
scratch="$(mktemp -d)"
demo="$scratch/home"
log="$scratch/engine.log"
pid=""
cleanup() {
  if [[ -n "$pid" ]]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  rm -rf "$scratch"
}
trap cleanup EXIT
engine="${NATIVE_SMOKE_ENGINE:-$scratch/ebb}"
if [[ -z "${NATIVE_SMOKE_ENGINE:-}" ]]; then
  go build -tags ebb_native,nethttpomithttp2 -o "$engine" ./cmd/ebb
fi
[[ -x "$engine" ]] || { echo "native smoke engine is not executable" >&2; exit 1; }
scripts/demo-home.sh "$demo" >/dev/null
port="${NATIVE_SMOKE_PORT:-47432}"
EBB_HOME="$demo" EBB_SANDBOX=1 "$engine" serve --port "$port" > "$log" 2>&1 &
pid=$!
for _ in $(seq 1 100); do
  [[ -f "$demo/.local/state/ebb/server.json" ]] && break
  kill -0 "$pid" 2>/dev/null || { echo "sandbox engine did not start" >&2; exit 1; }
  sleep 0.1
done
EBB_HOME="$demo" EBB_SANDBOX=1 EBB_PORT="$port" "$swift_bin/EbbNativeSmoke"
