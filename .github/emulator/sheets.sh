#!/usr/bin/env bash
# Prints the pictures into the job log, six to a sheet, so they can be read where only the log can be opened.
# fetch.py turns them back into files.
cd "${OUT:-emulator-out}" || exit 0
command -v montage > /dev/null || { sudo apt-get update -qq; sudo apt-get install -y -qq imagemagick > /dev/null; }
ls [0-9]*.png 2>/dev/null | xargs -n 6 | while read -r six; do
  n=$((n + 1)); f=$(printf 'sheet-%02d.jpg' "$n")
  montage -label '%t' $six -tile 6x1 -geometry 330x+6+6 -quality 60 "$f"
  echo "===SHEET $f"; base64 -w 4000 "$f"; echo "===SHEETEND"
done
