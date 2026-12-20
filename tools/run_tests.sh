#!/usr/bin/env bash
# Runs the headless test suite. Optional argument: filter (part of a file or test name).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/game"
godot --headless --path . --import >/dev/null 2>&1 || true
if [ $# -gt 0 ]; then
  godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn -- "$1"
else
  godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn
fi
