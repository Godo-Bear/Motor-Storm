#!/usr/bin/env bash
# Exports the game to dist/, ready for Cloudflare Workers or Pages.
# Needs Godot 4.6.3 (GODOT=/path/to/godot) with its web export template installed.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LIMIT=$((25 * 1024 * 1024))

rm -rf build/web
mkdir -p build/web dist
"$GODOT" --headless --import >/dev/null 2>&1
"$GODOT" --headless --export-release Web build/web/index.html
test -s build/web/index.pck || { echo "Export failed: no index.pck" >&2; exit 1; }

# -n keeps the archive byte-identical between builds, so git only stores the engine once.
gzip -9 -n -c build/web/index.wasm > build/web/index.wasm.bin
rm build/web/index.wasm
# Big uploaded models can push the pack over the limit, so it is cut up and web/shell.html joins it.
split -b 24M -d -a 2 build/web/index.pck build/web/index.pck.part
parts=$(find build/web -name 'index.pck.part*' | wc -l)
if [ "$parts" -gt 1 ]; then rm build/web/index.pck; else rm build/web/index.pck.part*; fi
node tools/patch_audio.mjs build/web
sed -i.bak "s/const PACK_PARTS = [0-9]*/const PACK_PARTS = $parts/" build/web/index.html && rm build/web/index.html.bak
cp assets/icon.svg web/_headers web/account.js web/online.js build/web/
touch build/web/.gdignore
rm -rf dist
mv build/web dist

while IFS= read -r file; do
  size=$(stat -c %s "$file" 2>/dev/null || stat -f %z "$file")
  if [ "$size" -gt "$LIMIT" ]; then
    echo "$file is $size bytes; Cloudflare rejects files over $LIMIT" >&2
    exit 1
  fi
done < <(find dist -type f)
du -sh dist
