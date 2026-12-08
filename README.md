# Pencil Name Topper

Parametric generator for name toppers that slide onto pencils, published as a static web app on GitHub Pages.
OpenSCAD runs as WebAssembly in the browser; no server is needed.

**Live:** https://michaelhq.github.io/pencil-name-topper/

## Features
- 3D preview with solid (three-point lighting and shadow), x-ray and wireframe view; every parameter with a description and tooltip; light/dark/system theme
- Several names at once (one per line); each name becomes its own topper
- Base follows the letters (`outline`, rounded or sharp corners) or is a rounded rectangle (`straight`)
- Letters raised, inlaid flush with the top (two colors with MMU or INDX) or engraved (recess only, one color)
- Round or hexagonal pencil hole (hexagon printed with a vertex on top, no supports needed)
- Hole along the name (front back) or across it (top bottom), as through hole or blind hole, centered automatically for each font and name
- Hole tube: the base is filled around the whole hole, so it stays closed between and under letters; blind holes keep a closed end
- Optional extension: the base continues around the hole beyond the name for a longer grip on the pencil
- 47 fonts (sans, serif, script, display, monospace), including Liberation Serif as a Times New Roman alternative; font picker with a preview of the first name; only the styles a font really has are offered, and fonts are downloaded only when needed
- Download as **3MF**: one object per name with the parts *Base* and *Letters*, each assigned to an extruder for PrusaSlicer (multi-material)
- Download as **STL**: one file for a single name, a ZIP with one STL per name for several names
- **Print with EasyPrint** / **Open in PrusaSlicer**: uploads the 3MF to Prusa's import service and opens it there
  (approach and endpoint taken from [Ghost Studio](https://github.com/gzeus/3D-Ghost-Generator), MIT; the endpoint is not publicly documented by Prusa)
- Shareable links: changed parameters are stored in the URL

## Files
| File | Purpose |
|---|---|
| `model.scad` | The model. Parameters use Customizer syntax; the comment above a parameter is its description. The hidden parameter `part` selects the part to render. |
| `config.js` | Title, file names, list and font parameter, parts with color parameter and default extruder, display labels |
| `fonts.json` | Fonts bundled with the generator (used by both fetch scripts) |
| `index.html`, `app.js`, `style.css` | User interface, preview (three.js), STL and 3MF export |
| `prusa.js` | Upload to Prusa and hand-off to EasyPrint or PrusaSlicer |
| `worker.js` | Loads the engine and renders with `-D name=value` (Manifold backend, `textmetrics` enabled) |
| `scripts/fetch-engine.sh` | Downloads OpenSCAD WASM 2025.03.25 (npm package `openscad-playground`) and the fonts (used by GitHub Actions) |
| `scripts/fetch-engine.ps1` | The same for Windows, for local testing |
| `scripts/test-local.ps1` | Local test server (PowerShell 7) |
| `scripts/push-changes.ps1` | Commit and push to `main` after a confirmation |
| `.github/workflows/pages.yml` | Builds and publishes on every push to `main` |

The engine (`engine/`) is not part of the repository; the workflow downloads it during the build.

## Fonts
`fonts.json` lists all bundled fonts: Liberation Sans and Noto Sans from the OpenSCAD Playground, all others
from [Google Fonts](https://github.com/google/fonts) (SIL Open Font License 1.1, Luckiest Guy and Permanent Marker
Apache License 2.0). Only static TTF files are used, because OpenSCAD cannot select weights of variable fonts.

To add a font:
1. Add an entry to `fonts.json`: family name as in the font file, folder in the google/fonts repository, one file per style (keys: regular, bold, italic, bold italic, light, light italic, extrabold, black), license file.
2. Optional: add the family to the `font_family` dropdown in `model.scad` (only used by desktop OpenSCAD; the web generator reads the list from `fonts.json`).

## Workflow (Windows, PowerShell 7)
Run the scripts from the project folder. Testing and publishing are separate steps.

    .\scripts\test-local.ps1         # 1. test locally: http://localhost:8000 (Ctrl+C to stop)
    .\scripts\push-changes.ps1       # 2. commit and push to main; GitHub Actions rebuilds the page

`test-local.ps1` downloads the engine on first use (`-Refresh` downloads it again) and serves the files
without caching, so a browser reload shows your latest changes. No Python needed.

## Licenses
- Code in this repository: MIT (see `LICENSE`)
- OpenSCAD (WebAssembly build): GPL-2.0-or-later
- Fonts: see `fonts.json`; the license of each font is copied to `engine/fonts/` during the build
