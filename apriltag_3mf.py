# /// script
# requires-python = ">=3.10"
# ///
"""Export AprilTag 36h11 plates as Orca/Bambu-ready two-color 3MF files.

Each group is an id range (``1-12``) or a single id (``7``), optionally
followed by a shape (``1-12:circle``). Every group writes one 3MF holding one
plate per id, laid out on a bed. All groups are checked before anything is
exported.

Usage:
    python apriltag_3mf.py 1-12
    python apriltag_3mf.py 1-12:circle 13-24:rounded_square_bolt --tag-size 40
    python apriltag_3mf.py 7 --shape rounded_square --plate-size 60 -o ~/prints

As a library:
    import apriltag_3mf
    path = apriltag_3mf.export(range(1, 13), shape="circle", tag_size=40)
"""

import argparse
import sys
from pathlib import Path

import scad_to_3mf

SCAD = scad_to_3mf.HERE / "scad" / "apriltag_plate.scad"
OUTPUT = scad_to_3mf.EXPORTS

SHAPES = ("circle", "rounded_square", "rounded_square_bolt")
DEFAULT_SHAPE = "rounded_square"
MAX_ID = 586  # the 36h11 family has ids 0-586

# keyword -> (SCAD variable, command-line flag, help). All values are mm
# except the booleans below.
NUMBERS = {
    "tag_size": ("tag_size", "black-border width of the tag (default 30)"),
    "plate_size": ("plate_size", "plate width, or diameter for circle "
                                 "(default: auto, 1.4x tag for squares, 1.7x for circle)"),
    "plate_thickness": ("plate_thickness", "plate thickness (default 3)"),
    "tag_raise": ("tag_raise", "height of the dark tag layer (default 0.6)"),
    "corner_radius": ("corner_radius", "rounded-square corner radius (default 3)"),
    "bolt_tab_length": ("bolt_tab_length", "bolt tab length past the plate (default 25)"),
    "bolt_tab_width": ("bolt_tab_width", "bolt tab width (default 20)"),
    "bolt_hole_dia": ("bolt_hole_dia", "bolt hole diameter (default 8.4, M8 clearance)"),
    "skirt_width": ("skirt_width", "skirt reach past each face (default 6)"),
    "skirt_thickness": ("skirt_thickness", "skirt height (default 0.6)"),
    "perf_length": ("perf_length", "perforation hole length along the edge (default 1.2)"),
    "perf_width": ("perf_width", "perforation hole width across the skirt (default 1.2)"),
    "perf_bridge": ("perf_bridge", "web between perforation holes (default 0.8)"),
    "gap": ("gap", "space between plates on the bed (default 4)"),
    "plate_cols": ("plate_cols", "plates per row; 0 = auto"),
}
BOOLEANS = {  # keyword -> (SCAD variable, help for the flag that turns it off)
    "on_edge": ("on_edge", "lay rounded-square plates flat instead of standing them on an edge"),
    "skirt": ("skirt", "no break-away skirt under on-edge plates"),
    "perforate": ("perforate", "no perforation where the skirt meets the plate"),
    "id_label": ("id_label", "do not engrave the id on the plate's back"),
}
COLORS = {"body_color": "plate color (default White)",
          "tag_color": "tag color (default Black)"}


def parse_ids(ids, spec):
    """Parse an id range or single id.

    Args:
        ids: ``"lo-hi"`` or ``"n"``.
        spec: The whole group spec, for error messages.

    Returns:
        (lo, hi).

    Raises:
        ValueError: ``ids`` is malformed, runs backwards or leaves 0-586.
    """
    parts = ids.split("-")
    if len(parts) not in (1, 2) or not all(p.strip().isdigit() for p in parts):
        raise ValueError(f"{spec!r}: expected an id (7) or a range (FIRST-LAST)")
    lo, hi = int(parts[0]), int(parts[-1])
    if lo > hi:
        raise ValueError(f"{spec!r}: range runs backwards")
    if hi > MAX_ID:
        raise ValueError(f"{spec!r}: ids must be within 0-{MAX_ID}")
    return lo, hi


def parse_group(spec, default_shape=DEFAULT_SHAPE):
    """Parse ``"lo-hi"``, ``"n"`` or either with ``":shape"``.

    Returns:
        (lo, hi, shape).

    Raises:
        ValueError: The spec is malformed or names an unknown shape.
    """
    ids, _, shape = spec.partition(":")
    if shape and shape not in SHAPES:
        raise ValueError(f"{spec!r}: shape must be one of {', '.join(SHAPES)}")
    lo, hi = parse_ids(ids, spec)
    return lo, hi, shape or default_shape


def _fmt(value):
    return f"{value:g}" if isinstance(value, (int, float)) else str(value)


def build_defines(ids, shape, **options):
    """Build OpenSCAD ``-D`` overrides.

    Args:
        ids: Iterable of tag ids.
        shape: One of SHAPES.
        **options: Any key of NUMBERS, BOOLEANS or COLORS; ``None`` is ignored.

    Returns:
        List of ``"VAR=VALUE"`` strings.

    Raises:
        ValueError: Unknown shape, option, or an id outside 0-586.
    """
    ids = [int(i) for i in ids]
    if not ids or min(ids) < 0 or max(ids) > MAX_ID:
        raise ValueError(f"ids must be a non-empty set within 0-{MAX_ID}")
    if shape not in SHAPES:
        raise ValueError(f"shape must be one of {', '.join(SHAPES)}")
    defines = [f"tag_ids={ids}", f'shape="{shape}"']
    for key, value in options.items():
        if value is None:
            continue
        if key in NUMBERS:
            defines.append(f"{NUMBERS[key][0]}={_fmt(value)}")
        elif key in BOOLEANS:
            defines.append(f"{BOOLEANS[key][0]}={'true' if value else 'false'}")
        elif key in COLORS:
            defines.append(f'{key}="{value}"')
        else:
            raise ValueError(f"unknown option {key!r}")
    return defines


def file_name(lo, hi, shape, tag_size):
    """Return the output file stem for a group."""
    ids = str(lo) if lo == hi else f"{lo}-{hi}"
    return f"apriltag_{ids}_{shape}_{_fmt(tag_size)}mm"


def export(ids, shape=DEFAULT_SHAPE, out_dir=OUTPUT, name=None, extra_defines=(),
           openscad=None, **options):
    """Export one 3MF holding a plate for each id.

    Args:
        ids: Iterable of tag ids (0-586), e.g. ``range(1, 13)``.
        shape: One of SHAPES.
        out_dir: Output folder, created if missing.
        name: File stem (default: built from ids, shape and tag size).
        extra_defines: Extra OpenSCAD ``-D`` overrides, each ``"VAR=VALUE"``.
        openscad: OpenSCAD binary (default: found automatically).
        **options: Dimensions and flags; see NUMBERS, BOOLEANS and COLORS,
            e.g. ``tag_size=40, plate_size=60, skirt=False``.

    Returns:
        Path of the written 3MF.
    """
    ids = list(ids)
    defines = build_defines(ids, shape, **options) + list(extra_defines)
    name = name or file_name(min(ids), max(ids), shape, options.get("tag_size") or 30)
    dst, _, _ = scad_to_3mf.export_scad(SCAD, out_dir, name, defines, openscad)
    return dst


def help_epilog():
    """Return the --help text."""
    return """\
shapes:
  circle               round plate, always printed flat
  rounded_square       square plate, rounded corners; stands on an edge on a
                       break-away skirt (snap it off after printing)
  rounded_square_bolt  rounded square plus a flat tab with a bolt hole;
                       stands on its +X edge on a skirt

group format:
  FIRST-LAST         a range of ids, default shape               1-12
  ID                 a single id, default shape                  7
  FIRST-LAST:SHAPE   a range of ids, in SHAPE                    1-12:circle
  ID:SHAPE           a single id, in SHAPE                       7:circle
  Each group writes one file. No spaces inside a group. Ids are 0-586.

examples:
  apriltag_3mf.py 1-12
      12 rounded squares, 30 mm tags -> exports/apriltag_1-12_rounded_square_30mm.3mf
  apriltag_3mf.py 1-12:circle 13-24:rounded_square_bolt --tag-size 40
      two files, 40 mm tags
  apriltag_3mf.py 7 --plate-size 60 --thickness 4 -o ~/prints
  apriltag_3mf.py 1-12 --flat --no-id-label
"""


def main(argv=None):
    """Parse arguments, validate every group, then export each one.

    Args:
        argv: Argument list; defaults to ``sys.argv[1:]``.

    Returns:
        Process exit code.
    """
    parser = argparse.ArgumentParser(
        description="Export AprilTag 36h11 plates as two-color 3MF files, one per group.",
        epilog=help_epilog(), formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("groups", nargs="+", metavar="GROUP",
                        help="tag ids for one file, optionally with a shape: "
                             "1-12, 7, 1-12:circle. See group format below")
    parser.add_argument("--shape", choices=SHAPES, default=DEFAULT_SHAPE,
                        help=f"shape for groups that name none (default {DEFAULT_SHAPE})")
    for key, (_, text) in NUMBERS.items():
        flag = "--thickness" if key == "plate_thickness" else "--" + key.replace("_", "-")
        parser.add_argument(flag, dest=key, type=float, metavar="MM" if key != "plate_cols" else "N",
                            help=text)
    parser.add_argument("--flat", dest="on_edge", action="store_false", default=None,
                        help=BOOLEANS["on_edge"][1])
    parser.add_argument("--no-skirt", dest="skirt", action="store_false", default=None,
                        help=BOOLEANS["skirt"][1])
    parser.add_argument("--no-perforation", dest="perforate", action="store_false", default=None,
                        help=BOOLEANS["perforate"][1])
    parser.add_argument("--no-id-label", dest="id_label", action="store_false", default=None,
                        help=BOOLEANS["id_label"][1])
    for key, text in COLORS.items():
        parser.add_argument("--" + key.replace("_", "-"), dest=key, metavar="COLOR", help=text)
    parser.add_argument("-o", "--output-dir", type=Path, default=OUTPUT,
                        help="where to write the 3MFs (default: exports/)")
    parser.add_argument("-D", dest="defines", action="append", default=[],
                        metavar="VAR=VALUE",
                        help="extra OpenSCAD override, e.g. -D 'bolt_tab_flush=false'; repeatable")
    parser.add_argument("--openscad", help="OpenSCAD binary (default: $OPENSCAD, PATH, macOS app)")
    args = parser.parse_args(argv)

    groups, errors = [], []
    for spec in args.groups:
        try:
            groups.append(parse_group(spec, args.shape))
        except ValueError as e:
            errors.append(str(e))
    if errors:
        sys.exit("apriltag_3mf: nothing exported\n  " + "\n  ".join(errors))

    options = {k: getattr(args, k) for k in (*NUMBERS, *BOOLEANS, *COLORS)}
    for lo, hi, shape in groups:
        dst = export(range(lo, hi + 1), shape, args.output_dir,
                     file_name(lo, hi, shape, args.tag_size or 30),
                     args.defines, args.openscad, **options)
        print(dst)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
