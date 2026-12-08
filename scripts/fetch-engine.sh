#!/usr/bin/env bash
# Holt die OpenSCAD-WASM-Engine (2025.03.25, Manifold-Backend) und eine Schriftauswahl nach ./engine
# Quelle: npm-Paket openscad-playground (GPL-2.0-or-later)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="2.4.0"
FONTS="fonts.conf LICENSE AUTHORS LiberationSans-Regular.ttf LiberationSans-Bold.ttf LiberationSans-Italic.ttf LiberationSans-BoldItalic.ttf NotoSans-Regular.ttf NotoSans-Bold.ttf NotoSans-Italic.ttf"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
( cd "$TMP" && npm pack "openscad-playground@$VERSION" --silent >/dev/null && tar xzf openscad-playground-*.tgz )

rm -rf engine && mkdir -p engine/fonts
cp "$TMP/package/dist/wasm/openscad.js" "$TMP/package/dist/wasm/openscad.wasm" engine/
unzip -oq "$TMP/package/dist/libraries/fonts.zip" $FONTS -d engine/fonts

# Zusaetzliche Google Fonts (SIL Open Font License 1.1), statische TTF aus github.com/google/fonts
GF="https://raw.githubusercontent.com/google/fonts/main/ofl"
for f in Regular Bold Italic BoldItalic Light LightItalic; do
  curl -sSfL -o "engine/fonts/ComicNeue-$f.ttf" "$GF/comicneue/ComicNeue-$f.ttf"
done
curl -sSfL -o engine/fonts/OFL-ComicNeue.txt "$GF/comicneue/OFL.txt"

# Liste der Fonts fuer den Worker
( cd engine/fonts && ls -1 | grep -E '\.(ttf|otf|conf)$' | node -e 'const l=require("fs").readFileSync(0,"utf8").trim().split("\n");console.log(JSON.stringify(l))' > list.json )
echo "Engine bereit:"; du -sh engine
