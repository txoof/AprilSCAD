/* ---------------------------------------------------------------------------
   AprilTag 36h11 renderer -- turns a tag id into the two solids a
   multi-material printer needs for a clean two-color print: no glue, no
   manual filament swap. Meant to be `use`d from another design alongside its
   own `color()` calls (see ../scad/apriltag_plate.scad), not run standalone.

   Bit data comes from `apriltags-36h11-0-586.scad`: the full 36h11 family,
   ids 0..586, TAG_36H11_BITS[id] indexed directly by id. It is the 6x6
   interior payload only, 0 = black, 1 = white, border excluded.

   The black portion is raised: the fixed one-module black border ring plus
   every payload cell whose bit is 0. The border ring carries no per-tag data
   (it is solid black for every id), so it is drawn from geometry alone.

   Two solids, never unioned with each other -- this is what makes a colored
   3MF export possible:
     - `april_tag_base()` -- the white background square, Z in [0, thickness].
       Does not depend on the tag id.
     - `april_tag_pattern()` -- the raised black layer: border ring + payload
       cells where bit == 0, Z in [thickness, thickness + raise_h].

   Coordinates: centred on X = Y = 0, Z = 0 at the base's underside. The grid
   is n = payload width + 2 (border on both sides) = 8 modules for 36h11.

   Implementation note: the black area is built as one difference() (the full
   square minus the white cells). A union() of a difference()-built frame with
   sibling squares silently dropped the frame in OpenSCAD's CGAL render.
   --------------------------------------------------------------------------- */

include <apriltags-36h11-0-586.scad>

/* [Tag] */
tag_id   = 1;    // which 36h11 id to preview  [0:586]
tag_edge = 50;   // outer black-square width, mm -- matches apriltag-gen's own --size convention
thickness = 1.0; // base plate height, mm  [0.4:0.1:3]
raise_h   = 0.6; // raised black layer height above the base, mm  [0.2:0.1:2]

/* [Colors] */
base_color  = "White";
raise_color = "Black";

/* [Render] */
$fn = $preview ? 16 : 32;
eps = 0.01;

// ---------------------------------------------------------------------------

module april_tag_base(edge = tag_edge, thickness = thickness) {
    linear_extrude(thickness)
        square(edge, center = true);
}

module april_tag_pattern(id = tag_id, edge = tag_edge, thickness = thickness, raise_h = raise_h) {
    bits = TAG_36H11_BITS[id];
    n    = len(bits) + 2;
    cell = edge / n;

    translate([0, 0, thickness])
        linear_extrude(raise_h)
            translate([-edge / 2, -edge / 2])
                // Black area = the full square minus the white cells only.
                // The border ring is outside the payload's row/col range, so
                // it is never subtracted and stays solid automatically -- no
                // separate frame primitive needed. (A union() of a
                // difference()-built frame with sibling squares was tried
                // first and silently dropped the frame entirely; this
                // single-difference form sidesteps that.)
                difference() {
                    square(edge);
                    // payload cells where the bit is 1 (white); row 0 is the
                    // tag's own top row as generated, placed toward +Y here
                    for (row = [0 : len(bits) - 1], col = [0 : len(bits[0]) - 1])
                        if (bits[row][col] == 1)
                            translate([(col + 1) * cell, (n - 2 - row) * cell])
                                square(cell);
                }
}

module april_tag(id = tag_id, edge = tag_edge, thickness = thickness, raise_h = raise_h,
                  base_color = base_color, raise_color = raise_color) {
    // standalone preview only -- a real two-color export colours the two
    // halves at the call site instead, see the file header
    color(base_color)  april_tag_base(edge = edge, thickness = thickness);
    color(raise_color) april_tag_pattern(id = id, edge = edge, thickness = thickness, raise_h = raise_h);
}

april_tag();
