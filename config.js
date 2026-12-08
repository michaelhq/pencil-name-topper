// Einstellungen des Generators (unabhaengig vom OpenSCAD-Modell)
export default {
  title: "Pencil Name Topper",
  // Basis fuer Dateinamen; ergaenzt um die Werte aus nameParams
  fileName: "pencil-name-topper",
  nameParams: ["text_string"],
  // Versteckter Parameter in model.scad, ueber den einzelne Teile gerendert werden
  partParam: "part",
  // Teile fuer Vorschau, STL und 3MF (Reihenfolge = Reihenfolge in PrusaSlicer)
  parts: [
    { id: "base",    label: "Basis",      colorParam: "base_color",    extruder: 1 },
    { id: "letters", label: "Buchstaben", colorParam: "letters_color", extruder: 2 },
  ],
  maxExtruders: 5,
};
