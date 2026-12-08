# Pencil Name Topper

Parametrischer Generator für Namens-Aufsätze für Bleistifte, als statische Web-App auf GitHub Pages.
OpenSCAD läuft als WebAssembly im Browser, es braucht keinen Server.

- Vorschau in 3D, Parameter im Formular, teilbare Links (Parameter im URL-Hash)
- Download als **3MF** mit zwei Teilen (Basis, Buchstaben) und Extruderzuordnung für PrusaSlicer (Multi-Material)
- Download als **STL** (beide Teile in einer Datei)

## Dateien
| Datei | Zweck |
|---|---|
| `model.scad` | Das Modell. Parameter mit Customizer-Kommentaren; der versteckte Parameter `part` wählt das Teil. |
| `config.js` | Titel, Dateiname, Teile mit Farbparameter und Standard-Extruder |
| `index.html`, `app.js`, `style.css` | Oberfläche, Vorschau (three.js), STL- und 3MF-Export |
| `worker.js` | Lädt die Engine und rendert mit `-D name=wert` (Backend Manifold) |
| `scripts/fetch-engine.sh` | Holt OpenSCAD-WASM 2025.03.25 (npm-Paket `openscad-playground`) und die Schriften (für GitHub Actions) |
| `scripts/fetch-engine.ps1` | Dasselbe für Windows, für lokale Tests |
| `.github/workflows/pages.yml` | Baut und veröffentlicht bei jedem Push auf `main` |

Die Engine (`engine/`) liegt nicht im Repo; der Workflow lädt sie beim Build.

## Schriften
Liberation Sans, Noto Sans (aus dem OpenSCAD Playground) und Comic Neue (Google Fonts, SIL Open Font License 1.1).
Weitere Schriften: TTF in `scripts/fetch-engine.sh` ergänzen und in `model.scad` ins Dropdown `font_family` aufnehmen.

## Lokal testen
Unter Windows in PowerShell:

    powershell -ExecutionPolicy Bypass -File .\scripts\fetch-engine.ps1
    python -m http.server 8000

Dann http://localhost:8000 öffnen.

## Lizenzen
- OpenSCAD (WebAssembly-Build): GPL-2.0-or-later
- Comic Neue: SIL Open Font License 1.1 (`engine/fonts/OFL-ComicNeue.txt`)
