#!/usr/bin/env bash
# Read-only benchmark of the Blood SnapGrid binary against the Node snap CLI
# on the real catalog ($SNAP_STORAGE or ~/.config/SnapGrid/storage).
# Usage: scripts/bench.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

STORAGE="${SNAP_STORAGE:-$HOME/.config/SnapGrid/storage}"
NEW_BIN="$ROOT/target/snapgrid"
if [ -x "$HOME/dev/snap-catalog/bin/snap" ]; then
  NODE_BIN="$HOME/dev/snap-catalog/bin/snap"
else
  NODE_BIN="$(command -v snap || true)"
fi

if [ ! -x "$NEW_BIN" ]; then
  echo "missing $NEW_BIN — run scripts/build.sh first" >&2
  exit 1
fi
if [ ! -d "$STORAGE" ]; then
  echo "storage not found: $STORAGE" >&2
  exit 1
fi

RUNS=3
QUERY="dark pricing"

now_ms() { echo $(( $(date +%s%N) / 1000000 )); }

# time_run <label> <cmd...>  -> prints median ms and per-run ms to stderr
time_run() {
  local label="$1"
  shift
  local times=()
  local i start end ms
  for i in $(seq 1 "$RUNS"); do
    start=$(now_ms)
    "$@" >/dev/null 2>&1
    end=$(now_ms)
    ms=$((end - start))
    times+=("$ms")
  done
  local sorted median
  sorted=$(printf '%s\n' "${times[@]}" | sort -n | tr '\n' ' ')
  median=$(printf '%s\n' "${times[@]}" | sort -n | sed -n "$(( (RUNS + 1) / 2 ))p")
  printf '%-34s median %6s ms   runs: %s\n' "$label" "$median" "${sorted% }" >&2
  echo "$median"
}

echo "storage: $STORAGE ($(find "$STORAGE/metadata" -name '*.json' 2>/dev/null | wc -l) metadata files)" >&2
echo "new:     $NEW_BIN ($(stat -c %s "$NEW_BIN") bytes)" >&2
if [ -n "${NODE_BIN:-}" ]; then
  echo "node:    $NODE_BIN" >&2
else
  echo "node:    snap CLI not found (skipping Node baseline)" >&2
fi
echo "runs per command: $RUNS (median reported)" >&2
echo >&2

new_stats=$(time_run "new stats --json" "$NEW_BIN" stats --json --storage "$STORAGE")
new_search=$(time_run "new search \"$QUERY\" --json" "$NEW_BIN" search "$QUERY" --json --storage "$STORAGE")
new_startup=$(time_run "new --version (startup)" "$NEW_BIN" --version)

node_stats="-"
node_search="-"
if [ -n "${NODE_BIN:-}" ]; then
  node_stats=$(time_run "node snap stats --json" "$NODE_BIN" stats --json --storage "$STORAGE")
  node_search=$(time_run "node snap search \"$QUERY\" --json" "$NODE_BIN" search "$QUERY" --json --storage "$STORAGE")
fi

bin_size=$(stat -c %s "$NEW_BIN")

echo >&2
echo "| metric | new (Blood) | node snap |" >&2
echo "|---|---:|---:|" >&2
printf '| stats --json (median ms) | %s | %s |\n' "$new_stats" "$node_stats" >&2
printf '| search "%s" --json (median ms) | %s | %s |\n' "$QUERY" "$new_search" "$node_search" >&2
printf '| startup --version (median ms) | %s | - |\n' "$new_startup" >&2
printf '| binary size (bytes) | %s | - |\n' "$bin_size" >&2
