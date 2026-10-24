#!/usr/bin/env bash
# Screenshot one or more screens. usage: bash docs/design/tools/shot.sh Main,Friends [dark]
# Output: docs/design/shots/<first-name>[-dark].png
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"; D="$(dirname "$HERE")"; MOCK="$D/mockups"
NAMES="$1"; MODE="${2:-light}"; FIRST="${NAMES%%,*}"; TAG="$FIRST"; [ "$MODE" = dark ] && TAG="$FIRST-dark"
TMP="$D/shots/.tmp-$TAG.html"
uv run python "$HERE/pack.py" "$MOCK/SplitMate — full app UI (1).html" "$D/screens" "$HERE/root_extra.html" "$TMP" "$NAMES" >/dev/null
N=$(echo "$NAMES" | tr ',' '\n' | wc -l); W=$(( N < 4 ? N*430+96 : 1816 ))
HASH=""; [ "$MODE" = dark ] && HASH="#dark"
"/c/Program Files/Google/Chrome/Application/chrome.exe" --headless=new --disable-gpu --user-data-dir="$(cygpath -w "$D/shots/.chrome-$TAG")" --hide-scrollbars --window-size=$W,1150 --virtual-time-budget=10000 \
  --screenshot="$(cygpath -w "$D/shots/$TAG.png")" "file:///$(cygpath -m "$TMP")$HASH" >/dev/null 2>&1 || true
rm -rf "$TMP" "$D/shots/.chrome-$TAG"; echo "$D/shots/$TAG.png"
