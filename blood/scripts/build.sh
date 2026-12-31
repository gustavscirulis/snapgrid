#!/usr/bin/env bash
# Build the SnapGrid Blood rewrite. CLI always; GUI when --gui is passed.
# Usage: scripts/build.sh [--gui]
set -euo pipefail

export PATH="$HOME/.blood/bin:$PATH"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

gui=0
for arg in "$@"; do
  case "$arg" in
    --gui) gui=1 ;;
    -h|--help)
      echo "usage: scripts/build.sh [--gui]"
      echo "  builds target/snapgrid; with --gui also builds target/snapgrid-gui"
      exit 0
      ;;
    *)
      echo "unknown argument: $arg" >&2
      echo "usage: scripts/build.sh [--gui]" >&2
      exit 2
      ;;
  esac
done

mkdir -p target

report() {
  local path="$1"
  local size
  size=$(stat -c %s "$path")
  printf 'built %s (%s bytes, %s KB)\n' "$path" "$size" "$((size / 1024))"
}

echo "building CLI: snapgrid.cli.main -> target/snapgrid"
blood build snapgrid.cli.main -o target/snapgrid
report target/snapgrid

if [ "$gui" = 1 ]; then
  echo "building GUI: snapgrid.gui.main -> target/snapgrid-gui"
  BLOOD_CC="$ROOT/scripts/wgpu-cc" blood build snapgrid.gui.main -o target/snapgrid-gui
  report target/snapgrid-gui
fi
