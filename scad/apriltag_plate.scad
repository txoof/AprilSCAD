/* ---------------------------------------------------------------------------
   AprilTag 36h11 plates -- one tag per plate, any size, three plate shapes,
   laid out on a print bed for a two-color (white plate, dark tag) 3MF export.

   Shapes (`shape`):
     "circle"               round plate. Always printed flat.
     "rounded_square"       square plate with rounded corners.
     "rounded_square_bolt"  rounded square plus a flat tab with a bolt hole.

   Orientation (`on_edge`, default true): rounded_square* plates stand on an
   edge with the tag face vertical, which packs many onto one bed. Each stands
   on a thin break-away skirt that runs along the edge on both faces; snap it
   off after printing. The rounded square stands on its bottom edge, the bolt
   shape on its +X edge (flush with the tab). Circles ignore on_edge: a disc
   would touch the bed along a line only, so it always lies flat.

   Two colors, never unioned with each other: the plate (plus skirt) is one
   solid, the raised dark tag layer another. Each is its own top-level
   statement, which is what lets OpenSCAD's lazy-union 3MF export keep them
   as separate colored parts (see scad_to_3mf.py).

   All lengths are mm. Tag ids are 0-586 (the 36h11 family).
   --------------------------------------------------------------------------- */

use <../libraries/apriltag_36h11.scad>

/* [Tags] */
tag_ids = [1, 2, 3, 4]; // 36h11 ids, one plate each, laid out in this order
shape   = "rounded_square"; // ["circle", "rounded_square", "rounded_square_bolt"]
tag_size   = 30;  // black-border width of the tag  [5:0.5:200]
// plate width (diameter for circle); 0 = auto: tag_size * 1.4 (squares), * 1.7 (circle)
plate_size = 0;   // [0:0.5:300]

/* [Plate] */
plate_thickness = 3;   // plate thickness, excluding the raised tag  [1:0.5:10]
tag_raise       = 0.6; // dark tag layer height above the plate's face  [0.2:0.1:2]
tag_embed       = 0.2; // how far the dark layer sinks into the plate so the two parts overlap  [0:0.05:1]
corner_radius   = 3;   // rounded-square corner radius  [0:0.5:30]

/* [Bolt tab] */
bolt_tab_length = 25;   // tab length past the plate's edge  [10:0.5:100]
bolt_tab_width  = 20;   // tab width; also the diameter of its round end  [10:0.5:60]
bolt_hole_dia   = 8.4;  // hole diameter, concentric with the round end (M8 clearance: 8.4)  [2:0.1:30]
bolt_tab_fillet = 3;    // fillet where the tab meets the plate  [0:0.5:10]
bolt_tab_flush  = true; // tab flush with the plate's +X edge instead of centred

/* [Print layout] */
on_edge        = true; // stand rounded-square plates on an edge (circles always lie flat)
skirt          = true; // break-away skirt under on-edge plates
skirt_width    = 6;    // how far the skirt reaches past each face of the plate  [2:0.5:20]
skirt_thickness = 0.6; // skirt height; a few layers  [0.2:0.1:2]
perforate      = true; // square perforations along the plate on each face, like toilet paper, so the skirt tears off
perf_length    = 1.2;  // each hole, along the edge  [0.4:0.1:5]
perf_width     = 1.2;  // each hole, across the skirt; the holes touch the plate's face  [0.4:0.1:5]
perf_bridge    = 0.8;  // web left between holes along the edge  [0.4:0.1:3]
gap            = 4;    // clear space between neighbouring plates  [0.5:0.5:50]
plate_cols     = 0;    // plates per row; 0 = auto (block closest to square)  [0:1:30]

/* [Id label] */
id_label = true;  // engrave each id on the plate's back
id_depth = 0.6;   // engraving depth  [0.2:0.1:2]
id_font  = "Liberation Sans:style=Bold";

/* [Colors] */
body_color = "White"; // plate, skirt, and the tag's background
tag_color  = "Black"; // the tag's dark modules

/* [Render] */
$fn = $preview ? 48 : 128;
eps = 0.01;

// ---------------------------------------------------------------------------

is_circle = shape == "circle";
is_bolt   = shape == "rounded_square_bolt";
is_square = shape == "rounded_square" || is_bolt;

pw  = plate_size > 0 ? plate_size : tag_size * (is_circle ? 1.7 : 1.4); // plate width / diameter
cr  = min(corner_radius, pw / 2);
thk = plate_thickness;

standing = on_edge && !is_circle;      // circles always lie flat
skirted  = standing && skirt;
tab_ext  = is_bolt ? bolt_tab_length : 0; // how far the part reaches past the plate's -Y edge
tab_x    = bolt_tab_flush ? pw / 2 - bolt_tab_width / 2 : 0; // tab centre line, X
bolt_y   = -pw / 2 - bolt_tab_length + bolt_tab_width / 2;   // hole and round-end centre, Y

assert(is_circle || is_square, "shape must be \"circle\", \"rounded_square\" or \"rounded_square_bolt\"");
assert(len(tag_ids) > 0, "tag_ids must list at least one id");
assert(min(tag_ids) >= 0 && max(tag_ids) <= 586, "tag_ids must be within 0-586 (36h11)");
assert(is_circle || pw >= tag_size * 1.25, "plate_size leaves under one bit of white margin around the tag");
assert(!is_circle || pw / 2 >= tag_size / 2 * sqrt(2) + 0.5, "disc too small: the tag's black corners reach past its edge");
assert(id_depth + tag_embed < thk, "id engraving reaches the tag layer");
assert(!is_bolt || bolt_tab_length >= bolt_tab_width / 2, "bolt tab shorter than its round end");
assert(!is_bolt || bolt_hole_dia < bolt_tab_width - 2, "bolt hole leaves under 1 mm of wall in the tab");
assert(!is_bolt || bolt_tab_width <= pw, "bolt tab wider than the plate");
assert(!(skirted && perforate) || perf_bridge >= 0.4, "perf_bridge under 0.4 mm is too thin to print");
assert(!(skirted && perforate) || perf_width < skirt_width, "perf_width wider than the skirt");
assert(skirt_thickness < pw / 4, "skirt_thickness too large for the plate");

// ---- Local frame: plate flat, face up. Plate body Z in [-thk, 0], tag layer
// above it, tab (bolt) off the -Y edge. Placement below rotates it upright.

module square_profile() {
    offset(r = cr) offset(delta = -cr) square([pw, pw], center = true);
}

module bolt_profile() {
    // square_profile() plus a tab off the -Y edge ending in a semicircle
    // round the hole. A flush tab covers the plate's rounded +X/-Y corner, so
    // that edge runs straight from plate to tab. The offset pair fillets the
    // concave corners where the tab meets the plate.
    difference() {
        offset(r = -bolt_tab_fillet) offset(delta = bolt_tab_fillet)
            union() {
                square_profile();
                hull() {
                    translate([tab_x - bolt_tab_width / 2, -pw / 2 + cr]) square([bolt_tab_width, eps]);
                    translate([tab_x, bolt_y]) circle(d = bolt_tab_width);
                }
            }
        translate([tab_x, bolt_y]) circle(d = bolt_hole_dia);
    }
}

module plate_profile() {
    if (is_circle) circle(d = pw);
    else if (is_bolt) bolt_profile();
    else square_profile();
}

module skirt_strip(len) {
    // One-thickness strip in its own frame: a runs across it, 0 at the plate's
    // face and thk at its back; b is height above the bed; t runs along the
    // edge. With perforate, a row of square holes through the strip touches
    // each face of the plate (the holes cut the skirt only, never the plate).
    pitch = perf_length + perf_bridge;
    n  = floor((len + perf_bridge) / pitch);
    t0 = (len - (n - 1) * pitch - perf_length) / 2; // first hole's start, row centred
    difference() {
        translate([-skirt_width, 0, 0]) cube([thk + 2 * skirt_width, skirt_thickness, len]);
        if (perforate)
            for (k = [0 : n - 1], a0 = [-perf_width, thk])
                translate([a0, -eps, t0 + k * pitch])
                    cube([perf_width, skirt_thickness + 2 * eps, perf_length]);
    }
}

module skirt_solid() {
    // The strip along the standing edge, mapped (a, b, t) -> the plate's local
    // frame: a = -Z, b = up from the bed. Both matrices have determinant +1.
    if (is_bolt) {
        y0 = bolt_tab_flush ? bolt_y : -pw / 2;
        multmatrix([[0, -1, 0, pw / 2], [0, 0, 1, y0], [-1, 0, 0, 0]])
            skirt_strip(pw / 2 - y0);
    } else {
        multmatrix([[0, 0, 1, -pw / 2], [0, 1, 0, -pw / 2], [-1, 0, 0, 0]])
            skirt_strip(pw);
    }
}

module body(id) {
    difference() {
        union() {
            translate([0, 0, -thk]) linear_extrude(thk) plate_profile();
            if (skirted) skirt_solid();
        }
        if (id_label)
            translate([0, 0, -thk - eps]) linear_extrude(id_depth + eps)
                mirror([1, 0, 0]) // reads correctly viewed from the back
                    text(str(id), size = min(pw / 8, 8), font = id_font,
                         halign = "center", valign = "center");
    }
}

module tag_layer(id) {
    april_tag_pattern(id = id, edge = tag_size, thickness = -tag_embed,
                      raise_h = tag_raise + tag_embed);
}

// ---- Placement ----

// Stand the plate up: tag face toward -Y. The rounded square rests on its -Y
// edge, the bolt shape on its +X edge (rotated a further -90 deg about Z).
module orient() {
    if (standing)
        translate([tab_ext / 2, -fy_off, pw / 2])
            rotate([90, 0, 0]) rotate([0, 0, is_bolt ? -90 : 0]) children();
    else
        translate([0, tab_ext / 2, thk]) children();
}

// footprint of one plate on the bed, and where its centre sits in Y when standing
fx = standing ? (is_bolt ? pw + tab_ext : pw) : pw;
fy = standing ? (skirted ? thk + 2 * skirt_width : thk + tag_raise) : pw + tab_ext;
fy_off = standing ? (skirted ? thk / 2 : (thk - tag_raise) / 2) : 0;
// (standing, bolt) fx: the part's long axis (plate + tab) runs along X

n_tags = len(tag_ids);
px = fx + gap;
py = fy + gap;
block  = [for (c = [1 : n_tags]) max(c * px, ceil(n_tags / c) * py)];
cols   = plate_cols > 0 ? min(plate_cols, n_tags) : search(min(block), block)[0] + 1;
rows   = ceil(n_tags / cols);
function slot(i) = [(i % cols - (cols - 1) / 2) * px,
                    ((rows - 1) / 2 - floor(i / cols)) * py, 0];

for (i = [0 : n_tags - 1]) {
    translate(slot(i)) color(body_color) orient() body(tag_ids[i]);
    translate(slot(i)) color(tag_color)  orient() tag_layer(tag_ids[i]);
}
