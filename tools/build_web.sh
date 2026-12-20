#!/usr/bin/env bash
# Builds the web export into the repository root (served by GitHub Pages).
# Usage: tools/build_web.sh   (needs `godot` 4.x with web export templates on PATH)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/game"
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . --export-release "Web" ../index.html
ls -la "$ROOT"/index.*
