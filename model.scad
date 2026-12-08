/*[Name Settings]*/
text_string      = "Mickey";
font_family      = "Comic Neue"; // [Comic Neue, Liberation Sans, Noto Sans]
font_style       = "Bold"; // [Default, Regular, Bold, Italic, Bold Italic, Light, Light Italic]
letter_height    = 12;   // Height (size) of the text, mm
letter_thickness = 1.4;  // Height of the raised text on top, mm
base_height      = 12;   // Height (size) of the base, mm
outline_margin   = 2.3;    // How far the outline expands beyond the text, mm

/*[Hole Settings]*/
hole_orientation = "FRONTBACK";   // ["FRONTBACK", "TOPBOTTOM"]
hole_diameter    = 7.8;           // mm
hole_length      = 150;           // mm (≥ base_height when TOPBOTTOM; ≥ name depth when FRONTBACK)
hole_x           = 21;            // Adjust for TOPBOTTOM hole, mm
hole_y           = 4;             // Adjust for FRONTBACK hole, mm
hole_z           = base_height / 2; // mm

/*[Color]*/
base_color    = "#1B40D1";   // color of the outline/base
letters_color = "#FFFFFF";  // color of the raised letters

/*[Direction/Aligment]*/
rtl          = false;
text_halign  = rtl ? "right" : "left";

/*[Hidden]*/
// Wird vom Web-Generator gesetzt: "all", "base" oder "letters"
part = "all";
font_name = font_style == "Default"
    ? font_family
    : str(font_family, ":style=", font_style);

module base_with_tunnel() {
    difference() {
            linear_extrude(height = base_height)
            offset(delta = outline_margin)
                text(
                    text_string,
                    size   = letter_height,
                    font   = font_name,
                    halign = text_halign,
                    valign = "baseline"
                );

        // ────────────────────────────────────────────────────────
        // Tunnel cylinder
        //    – FRONTBACK: cuts front/back faces, axis = X:
        //    – TOPBOTTOM: cuts top/bottom faces, axis = Y:
        // ────────────────────────────────────────────────────────
        if (hole_orientation == "FRONTBACK") {
            translate([ 0, hole_y, hole_z ])
                rotate([ 0, 90, 0 ])
                    cylinder(
                        d      = hole_diameter,
                        h      = hole_length,
                        center = true,
                        $fn    = 100
                    );
        }
        else if (hole_orientation == "TOPBOTTOM") {
            translate([ hole_x, 0, hole_z ])
                rotate([ 90, 0, 0 ])
                    cylinder(
                        d      = hole_diameter,
                        h      = hole_length,
                        center = true,
                        $fn    = 100
                    );
        }
        else {
            echo("Error: hole_orientation must be \"FRONTBACK\" or \"TOPBOTTOM\".");
        }
    }
}

module raised_letters() {
    translate([ 0, 0, base_height ])
        linear_extrude(height = letter_thickness)
            text(
                text_string,
                size   = letter_height,
                font   = font_name,
                halign = text_halign,
                valign = "baseline"
            );
}

module name_topper() {
    if (part == "all" || part == "base")    color(base_color)    base_with_tunnel();
    if (part == "all" || part == "letters") color(letters_color) raised_letters();
}

name_topper();
