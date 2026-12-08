#!/usr/bin/env bash
# Downloads the OpenSCAD WASM engine (2025.03.25, Manifold backend) and the fonts listed in fonts.json to ./engine
# Engine source: npm package openscad-playground (GPL-2.0-or-later)
# Fonts: "playground" fonts come from the same package, all others from github.com/google/fonts
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="2.4.0"
GF="https://raw.githubusercontent.com/google/fonts/main"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
( cd "$TMP" && npm pack "openscad-playground@$VERSION" --silent >/dev/null && tar xzf openscad-playground-*.tgz )

rm -rf engine && mkdir -p engine/fonts
cp "$TMP/package/dist/wasm/openscad.js" "$TMP/package/dist/wasm/openscad.wasm" engine/
unzip -oq "$TMP/package/dist/libraries/fonts.zip" -d "$TMP/fonts"
cp "$TMP/fonts/fonts.conf" engine/fonts/
cp "$TMP/fonts/LICENSE" engine/fonts/LICENSE-Liberation-Noto.txt

# One line per file: source <TAB> file ; license files are renamed to <Family>-<license>
node -e '
const fonts = require("./fonts.json");
for (const f of fonts) {
  for (const file of Object.values(f.styles)) console.log(`${f.source}\t${file}\t${file}`);
  if (f.license) console.log(`${f.source}\t${f.license}\t${f.family.replace(/ /g, "")}-${f.license}`);
}' | while IFS=$'\t' read -r src file target; do
  if [ "$src" = "playground" ]; then
    cp "$TMP/fonts/$file" "engine/fonts/$target"
  else
    curl -sSfL -o "engine/fonts/$target" "$GF/$src/$file"
  fi
done

# Font list for the worker
node -e '
const fonts = require("./fonts.json");
const list = { base: ["fonts.conf", "LiberationSans-Regular.ttf"], families: {} };
for (const f of fonts) list.families[f.family] = f.styles;
require("fs").writeFileSync("engine/fonts/list.json", JSON.stringify(list));'
echo "Engine ready:"; du -sh engine
