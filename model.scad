// Pencil Name Topper
// Parameters use OpenSCAD Customizer syntax. The comment line directly above a
// parameter is its description (shown as tooltip in the web generator).
// Requires the experimental feature textmetrics (--enable=textmetrics).

/* [Text] */
// Name printed on the topper. In the web generator, enter one name per line to create several toppers at once.
text_string = "Your Name";
// Font family. In the web generator the list comes from fonts.json. Liberation Serif is similar to Times New Roman, Liberation Sans to Arial.
font_family = "Comic Neue"; // [Abril Fatface, Alfa Slab One, Amatic SC, Anton, Archivo Black, Arvo, Audiowide, Bangers, Barlow, Bebas Neue, Black Ops One, Bungee, Caveat Brush, Cinzel Decorative, Comic Neue, Courier Prime, Creepster, Crimson Text, DM Serif Display, Fira Sans, Great Vibes, Indie Flower, Kalam, Kaushan Script, Lato, Liberation Mono, Liberation Sans, Liberation Serif, Lilita One, Lobster, Luckiest Guy, Noto Sans, PT Sans, PT Serif, Pacifico, Permanent Marker, Poppins, Press Start 2P, Righteous, Rubik Mono One, Russo One, Satisfy, Shadows Into Light, Sniglet, Special Elite, Titan One, Ubuntu]
// Font style. The web generator lists only the styles available for the selected font.
font_style = "bold"; // [regular, bold, italic, bold italic, light, light italic, extrabold, black]
// Size of the letters in mm (cap height roughly equals this value).
letter_height = 12; // [5:0.5:40]
// Letters: raised on top of the base, inlaid flush into the base (two colors with MMU or INDX; the 3MF assigns base and letters to different extruders), engraved (recess only, one color) or none (base only, one color; e.g. with base shape letters).
letter_mode = "raised"; // [raised, inlaid, engraved, none]
// Height of raised letters, or depth of inlaid and engraved letters, in mm (inlaid and engraved: at most 2 mm).
letter_thickness = 1.4; // [0.2:0.2:5]
// Spacing between the letters as a factor (1 = normal). Below 1 the letters move closer and overlap, which keeps them connected with the base shape letters.
letter_spacing = 1; // [0.6:0.01:1.3]

/* [Base] */
// Shape of the base: outline follows the letters with a margin, straight is a rectangle around the whole name, letters uses the letters themselves without margin. For letters, use a heavy font, reduce the letter spacing so the letters overlap, and choose a letter height of about twice the hole size, so the hole stays inside the letters.
base_shape = "outline"; // [outline, straight, letters]
// Thickness of the base in mm. Must be larger than the hole.
base_height = 12; // [4:0.5:30]
// How far the base extends beyond the letters in mm.
outline_margin = 2.3; // [0.5:0.1:10]
// Corners of the outline base: rounded avoids spikes at sharp letter corners, sharp keeps pointed corners (can create spikes with some fonts).
outline_corners = "rounded"; // [rounded, sharp]
// Corner radius of the straight base in mm (ignored for the outline base).
corner_radius = 2; // [0:0.5:10]

/* [Hole] */
// Shape of the pencil hole. Use hexagon for hexagonal pencils; a vertex points up so the hole prints without supports.
hole_shape = "round"; // [round, hexagon]
// Hole size in mm: diameter for round holes, width across flats for hexagonal holes. Add about 0.2 to 0.4 mm clearance to the pencil size (e.g. 7.3 for 7 mm pencils).
hole_diameter = 7.8; // [3:0.1:15]
// Direction of the hole: front back runs along the name (left to right), top bottom runs across the name (bottom to top).
hole_orientation = "front back"; // [front back, top bottom]
// Through hole (open at both ends) or blind hole (closed at one end).
hole_type = "through"; // [through, blind]
// Side where a blind hole opens and where the extension is added: bottom or top for top bottom holes, left (start of the name) or right for front back holes. Only used for blind holes or with an extension.
hole_side = "left"; // [bottom, top, left, right]
// Depth of a blind hole in mm, measured from the opening (the extension included). It must reach at least 5 mm into the name beyond the extension, and a closed end of at least hole wall thickness remains; for top bottom holes the end follows the letter contour.
hole_depth = 25; // [5:1:150]
// Wall thickness around the hole in mm, used for the hole tube, the extension and the closed end of a blind hole.
hole_wall = 2; // [1:0.2:6]
// Fills the base around the hole (a tube with hole wall thickness) within the outer contour of the name, so the hole stays closed between letters. For top bottom holes only the half of the name on the opening side is filled; the other half keeps the letter contour. Not used with the base shape letters.
hole_tube = true;
// The hole is centered automatically: front back holes in the middle between the lowest and highest point of the letters (descenders such as g or y included), top bottom holes in the middle of the name. This value shifts it in mm.
hole_offset = 0; // [-30:0.5:30]

/* [Extension] */
// Extends the base around the hole beyond the name on the hole opening side, in mm (0 = no extension). Gives the pencil a longer grip, useful for top bottom holes.
extension_length = 0; // [0:1:100]

/* [Colors] */
// Color of the base (preview only; in the 3MF the extruder assignment decides the filament).
base_color = "#1B40D1";
// Color of the raised letters (preview only).
letters_color = "#FFFFFF";

/* [Hidden] */
// Set by the web generator: "all", "base" or "letters"
part = "all";
style_names = [["regular", "Regular"], ["bold", "Bold"], ["italic", "Italic"], ["bold italic", "Bold Italic"],
               ["light", "Light"], ["light italic", "Light Italic"], ["extrabold", "ExtraBold"], ["black", "Black"]];
style_idx = search([font_style], style_names)[0];
font_name = style_idx == [] ? font_family : str(font_family, ":style=", style_names[style_idx][1]);

hole_z = base_height / 2;
// For a hexagon, hole_diameter is across flats; the cylinder needs the circumscribed diameter.
hole_d = hole_shape == "hexagon" ? hole_diameter / cos(30) : hole_diameter;
hole_fn = hole_shape == "hexagon" ? 6 : 100;
// Axis of the hole: 0 = X (front back), 1 = Y (top bottom)
axis = hole_orientation == "top bottom" ? 1 : 0;
// Opening side: -1 = bottom/left, +1 = top/right (bottom and left are equivalent, as are top and right)
side = (hole_side == "top" || hole_side == "right") ? 1 : -1;
tm = textmetrics(text_string, size = letter_height, font = font_name, halign = "left", valign = "baseline", spacing = letter_spacing);
// Automatic hole position across its axis: front back in the middle of the letters' height
// (descenders included), top bottom in the middle of the text
hole_t = (axis == 0 ? tm.position[1] + tm.size[1] / 2 : tm.position[0] + tm.size[0] / 2) + hole_offset;
// Margin of the base around the letters (none for the base shape letters)
margin = base_shape == "letters" ? 0 : outline_margin;
bb_min = tm.position - [margin, margin];
bb_max = tm.position + tm.size + [margin, margin];
ext = max(extension_length, 0);
// Outer ends of the topper along the hole axis (extension included)
end_lo = bb_min[axis] - (side < 0 ? ext : 0);
end_hi = bb_max[axis] + (side > 0 ? ext : 0);

// Blind hole: at least min_engagement mm into the name (beyond the extension),
// at most so that a closed end of hole_wall remains
min_engagement = 5;
min_depth = ext + min_engagement;
max_depth = end_hi - end_lo - hole_wall;
depth = min(max(hole_depth, min_depth), max_depth);
// Axis range of the hole: through = whole length, blind = from the opening end inwards
hole_a = hole_type != "blind" ? end_lo - 1 : (side < 0 ? end_lo - 1 : end_hi - depth);
hole_b = hole_type != "blind" ? end_hi + 1 : (side < 0 ? end_lo + depth : end_hi + 1);

// Letters: raised, or sunk into the base (inlaid = filled with the letters part, engraved = recess only)
inlay = letter_mode == "inlaid" || letter_mode == "engraved";
max_recess = 2;
letter_depth = inlay ? min(max(letter_thickness, 0.2), max_recess, base_height - 0.6) : max(letter_thickness, 0.2);
if (letter_thickness < 0.2) echo("WARNING: letter_thickness is at least 0.2 mm.");
if (inlay && letter_thickness > max_recess) echo(str("WARNING: inlaid and engraved letters are at most ", max_recess, " mm deep."));
if (inlay && base_height - letter_depth < hole_z + hole_d / 2 + 0.6)
    echo("WARNING: the inlaid letters reach into the hole; reduce the depth or increase base_height.");

if (hole_d >= base_height) echo("WARNING: the hole is larger than base_height; increase base_height.");
if (hole_type == "blind" && hole_depth < min_depth)
    echo(str("WARNING: hole_depth increased to ", min_depth, " mm so that the hole reaches ", min_engagement, " mm into the name beyond the extension."));
if (hole_type == "blind" && hole_depth > max_depth)
    echo(str("WARNING: hole_depth reduced to ", depth, " mm to keep a closed end of ", hole_wall, " mm."));

module name_text() {
    text(text_string, size = letter_height, font = font_name, halign = "left", valign = "baseline", spacing = letter_spacing);
}

module base_2d() {
    if (base_shape == "straight") {
        r = min(corner_radius, (bb_max[1] - bb_min[1]) / 2 - 0.01);
        offset(r = r) offset(delta = -r)
            translate(bb_min) square(bb_max - bb_min);
    } else if (base_shape == "letters") {
        name_text();
    } else {
        if (outline_corners == "sharp") offset(delta = outline_margin) name_text();
        else offset(r = outline_margin) name_text();
    }
}

// Radius for closing gaps between letters around a front back hole
tube_r = (hole_d + 2 * hole_wall) / 2;

// Solid strip around the hole: hole tube (whole hole length plus closed end) and/or extension
module strip_2d(a, b) {
    w = hole_d + 2 * hole_wall;
    if (axis == 0) translate([a, hole_t - w / 2]) square([b - a, w]);
    else           translate([hole_t - w / 2, a]) square([w, b - a]);
}
module tube_2d() {
    // The tube only fills gaps inside the contour of the name, so it never sticks out at the ends.
    // For top bottom holes it only fills the half of the name on the opening side;
    // on the other side the hole follows the letter contour (see hole()).
    mid = (bb_min[axis] + bb_max[axis]) / 2;
    if (hole_tube && base_shape != "letters") intersection() {
        // front back: morphological closing of the base (fills gaps narrower than the tube, keeps the
        // rounded contour at the ends); top bottom: convex hull, filled on the opening side only
        if (axis == 0) offset(r = -tube_r) offset(r = tube_r) base_2d();
        else hull() base_2d();
        if (axis == 1) {
            if (side < 0) strip_2d(end_lo, mid); else strip_2d(mid, end_hi);
        } else if (hole_type == "blind") {
            if (side < 0) strip_2d(end_lo, end_lo + depth + hole_wall);
            else          strip_2d(end_hi - depth - hole_wall, end_hi);
        } else {
            strip_2d(end_lo, end_hi);
        }
    }
    if (ext > 0) {
        if (side < 0) strip_2d(end_lo, mid); else strip_2d(mid, end_hi);
    }
}

// Hole between the axis coordinates a and b
module hole_between(a, b) {
    if (axis == 0) {
        translate([a, hole_t, hole_z]) rotate([0, 90, 0])
            cylinder(d = hole_d, h = b - a, $fn = hole_fn);
    } else {
        translate([hole_t, a, hole_z]) rotate([-90, 0, 0]) rotate([0, 0, 30])
            cylinder(d = hole_d, h = b - a, $fn = hole_fn);
    }
}

module hole() {
    if (axis == 1 && hole_type == "blind") {
        // Top bottom blind hole: inside the letters the hole stays hole_wall away from the contour,
        // so it ends following the letter shape and never breaks through at the closed end
        mid = (bb_min[1] + bb_max[1]) / 2;
        intersection() {
            hole_between(hole_a, hole_b);
            translate([0, 0, -1]) linear_extrude(height = base_height + 2) union() {
                offset(delta = -hole_wall) union() { base_2d(); tube_2d(); }
                // open towards the opening side, where the tube is solid
                if (side < 0) translate([hole_t - hole_d / 2, end_lo - 1]) square([hole_d, mid - end_lo + 1]);
                else          translate([hole_t - hole_d / 2, mid])        square([hole_d, end_hi + 1 - mid]);
            }
        }
    } else {
        hole_between(hole_a, hole_b);
    }
}

module base_with_hole() {
    difference() {
        linear_extrude(height = base_height) union() { base_2d(); tube_2d(); }
        hole();
        // Recess for inlaid or engraved letters
        if (inlay) translate([0, 0, base_height - letter_depth])
            linear_extrude(height = letter_depth + 1) name_text();
    }
}

// Letters part: raised on top of the base, or the filling of the recess (inlaid); none when engraved
module letters() {
    if (letter_mode == "engraved" || letter_mode == "none") {
        // recess only or base only: no letters part
    } else if (inlay) {
        difference() {
            translate([0, 0, base_height - letter_depth])
                linear_extrude(height = letter_depth) name_text();
            hole();
        }
    } else {
        translate([0, 0, base_height])
            linear_extrude(height = letter_depth) name_text();
    }
}

module name_topper() {
    if (part == "all" || part == "base")    color(base_color)    base_with_hole();
    if ((part == "all" || part == "letters") && letter_mode != "engraved" && letter_mode != "none") color(letters_color) letters();
}

name_topper();
