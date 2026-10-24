#!/usr/bin/env bash
# Build the full single-file mock: bash docs/design/tools/build.sh
HERE="$(cd "$(dirname "$0")" && pwd)"; D="$(dirname "$HERE")"; MOCK="$D/mockups"
uv run python "$HERE/pack.py" "$MOCK/SplitMate — full app UI (1).html" "$D/screens" "$HERE/root_extra.html" "$MOCK/SplitMate — full app UI v2.html"
