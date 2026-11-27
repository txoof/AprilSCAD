# ApirlTag-SCAD

Export AprilTag 36h11 plates as two-color 3MF files that open ready to print in
Orca Slicer or Bambu Studio. Give it a range of tag ids and a shape; it writes
one 3MF per range, with every plate laid out on the bed, the plate as filament 1
and the raised tag as filament 2.

This project was generated at NPEC by Aaron Ciuffo.

| | |
|:---:|:---:|
| ![Circle, flat](docs/images/flat_circle.png)<br>`circle` | ![Rounded square, flat](docs/images/flat_rounded_square.png)<br>`rounded_square` |
| ![Rounded square with bolt tab, flat](docs/images/flat_rounded_square_bolt.png)<br>`rounded_square_bolt` | ![Tags 1-12 standing on skirts](docs/images/layout_1-12_angled.png)<br>Tags 1-12 packed on one bed, standing on skirts |

The three shapes are shown lying flat, from above. The layout is the default
`rounded_square` set, ids 1-12; a [top view](docs/images/layout_1-12_top.png) is
also included.

## Requirements

- Python 3.10 or newer (standard library only)
- [OpenSCAD](https://openscad.org) 2021.01 or newer. It is found through
  `$OPENSCAD`, then `PATH`, then `/Applications/OpenSCAD.app` on macOS.

## Usage

```
python apriltag_3mf.py 1-12                          # 12 rounded squares
python apriltag_3mf.py 1-12:circle 13-24:rounded_square_bolt --tag-size 40
python apriltag_3mf.py 7 --plate-size 60 --thickness 4 -o ~/prints
python apriltag_3mf.py --help
```

A group is `FIRST-LAST` or a single `ID`, optionally followed by `:SHAPE`. Each
group writes one file, `exports/apriltag_<ids>_<shape>_<tag size>mm.3mf` by
default. Any id from 0 to 586 is allowed; there are no reserved ranges. All
groups are checked before anything is exported.

From Python:

```python
import apriltag_3mf
apriltag_3mf.export(range(1, 13), shape="circle", tag_size=40, out_dir="out")
```

## Shapes

| Shape | Description | Printed |
|---|---|---|
| `circle` | round plate | flat, always |
| `rounded_square` | square plate with rounded corners | on its bottom edge, on a skirt |
| `rounded_square_bolt` | rounded square plus a flat tab with a bolt hole | on its +X edge, on a skirt |

Plates that stand on an edge pack far more densely on a bed than flat ones. Each
stands on a thin break-away skirt that runs along the edge on both faces. Snap
it off after printing and lightly sand the edge. The skirt is one
thickness, perforated like toilet paper: a row of square holes along each face of the plate,
with small webs between them, so it tears off cleanly. Circles always lie flat, since
a disc standing on its rim touches the bed along a line only. Use `--flat` to lay
the other shapes down too, or `--no-skirt` to drop the skirt.

## Dimensions

Every length is in mm. Each option is a command-line flag (`--tag-size`, ...) and
a keyword argument to `export()`.

| Option | Default | Meaning |
|---|---|---|
| `tag_size` | 30 | black-border width of the tag |
| `plate_size` | auto | plate width, or diameter for `circle` (auto: 1.4x tag for squares, 1.7x for circle) |
| `plate_thickness` (`--thickness`) | 3 | plate thickness, excluding the raised tag |
| `tag_raise` | 0.6 | height of the dark tag layer |
| `corner_radius` | 3 | rounded-square corner radius |
| `bolt_tab_length` / `bolt_tab_width` | 25 / 20 | bolt tab size |
| `bolt_hole_dia` | 8.4 | bolt hole (8.4 is M8 clearance) |
| `skirt_width` / `skirt_thickness` | 6 / 0.6 | skirt reach past each face / height |
| `perf_length` / `perf_width` / `perf_bridge` | 1.2 / 1.2 / 0.8 | perforation hole size along the edge / across the skirt, and the web between holes (`--no-perforation` to turn off) |
| `gap`, `plate_cols` | 4, auto | spacing on the bed; plates per row |
| `id_label` | on | engrave the id on the plate's back (`--no-id-label` to turn off) |
| `body_color`, `tag_color` | White, Black | colors recorded in the 3MF |

Anything else in `scad/apriltag_plate.scad` can be set with `-D 'VAR=VALUE'`.
Plate size must leave at least one tag bit (tag size / 8) of white around the
tag; the script stops with a message if it does not.

## How it works

- `scad/apriltag_plate.scad` builds the plates. The white plate and the dark tag
  layer are separate top-level colored solids.
- `scad_to_3mf.py` runs OpenSCAD's lazy-union 3MF export, then rewrites the file
  so each plate becomes one object with two parts, one filament per color. It
  also works on any other multi-color `.scad`:
  `python scad_to_3mf.py part.scad -D 'VAR=VALUE'`.
- `libraries/` holds the 36h11 bit data and renderer.

Open `scad/apriltag_plate.scad` in OpenSCAD to preview, or adjust values in its
Customizer panel.

## Tests

```
python -m unittest discover tests
```

The export tests are skipped if OpenSCAD is not installed.

## Credits and license

MIT License, Copyright (c) 2026 Aaron Ciuffo. See `LICENSE`.

The tag bit patterns are the AprilTag 36h11 family from the
[AprilTag project](https://april.eecs.umich.edu/software/apriltag) (University
of Michigan, AprilRobotics).
