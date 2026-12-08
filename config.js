// Generator settings (independent of the OpenSCAD model)
export default {
  title: "Pencil Name Topper",
  subtitle: "Adjust the parameters, check the preview, then download a 3MF (multi-material, PrusaSlicer) or STL.",
  // Base for download file names
  fileName: "pencil-name-topper",
  // Parameter that accepts a list (one value per line); one topper is generated per line
  listParam: "text_string",
  // Gap between toppers in mm when several names are generated
  listGap: 5,
  // Parameter with the font family; the worker loads only the font files of this family
  fontParam: "font_family",
  // Parameter with the font style; only the styles available for the selected family are offered
  styleParam: "font_style",
  // Hidden parameter in model.scad used to render individual parts
  partParam: "part",
  // Parts for preview, STL and 3MF (order = order in PrusaSlicer)
  parts: [
    { id: "base",    label: "Base",    colorParam: "base_color",    extruder: 1 },
    // when(v): the part exists only if this returns true (engraved letters have no letters part)
    { id: "letters", label: "Letters", colorParam: "letters_color", extruder: 2, when: (v) => !["engraved", "none"].includes(v.letter_mode) },
  ],
  maxExtruders: 5,
  // Dependencies between parameters (v = current values):
  //   enabled(v): field is shown only when this returns true
  //   min(v) / max(v): dynamic limits for number fields
  //   options(v): allowed option values; mapTo[old] picks the replacement when the current value is not allowed
  dependencies: {
    letters_color: { enabled: (v) => !["engraved", "none"].includes(v.letter_mode) },
    extruder_letters: { enabled: (v) => !["engraved", "none"].includes(v.letter_mode) },
    letter_thickness: { enabled: (v) => v.letter_mode !== "none", max: (v) => (v.letter_mode === "raised" ? 5 : 2) },
    // Base shape letters: no engraving (it would remove the whole top), no margin
    letter_mode: {
      options: (v) => (v.base_shape === "letters" ? ["none", "raised", "inlaid"] : ["raised", "inlaid", "engraved", "none"]),
      mapTo: { engraved: "none" },
    },
    outline_margin: { enabled: (v) => v.base_shape !== "letters" },
    hole_tube: { enabled: (v) => v.base_shape !== "letters" },
    hole_side: {
      enabled: (v) => v.hole_type === "blind" || v.extension_length > 0,
      options: (v) => (v.hole_orientation === "top bottom" ? ["bottom", "top"] : ["left", "right"]),
      mapTo: { bottom: "left", top: "right", left: "bottom", right: "top" },
    },
    // A blind hole must reach at least 5 mm into the name beyond the extension (same rule as in model.scad)
    hole_depth: { enabled: (v) => v.hole_type === "blind", min: (v) => (v.extension_length || 0) + 5 },
    corner_radius: { enabled: (v) => v.base_shape === "straight" },
    outline_corners: { enabled: (v) => v.base_shape === "outline" },
  },
  // Optional display labels for parameters (default: name with underscores replaced)
  labels: {
    text_string: "Names",
    outline_corners: "Outline corner style",
    corner_radius: "Straight corner radius",
    hole_type: "Hole type",
    hole_side: "Hole opening side",
  },
};
