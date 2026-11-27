"""Smoke tests: each shape exports a 3MF with one object per id and two filaments.

Run with ``python -m unittest discover tests`` from the repository root.
Skipped when OpenSCAD is not installed.
"""

import shutil
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import apriltag_3mf  # noqa: E402
import scad_to_3mf  # noqa: E402

HAVE_OPENSCAD = bool(shutil.which(scad_to_3mf.find_openscad()))


class ParseTests(unittest.TestCase):
    def test_group_forms(self):
        self.assertEqual(apriltag_3mf.parse_group("1-12"), (1, 12, "rounded_square"))
        self.assertEqual(apriltag_3mf.parse_group("7:circle"), (7, 7, "circle"))

    def test_rejects_bad_groups(self):
        for bad in ("12-1", "0-587", "a", "1-2:oval"):
            with self.assertRaises(ValueError):
                apriltag_3mf.parse_group(bad)


@unittest.skipUnless(HAVE_OPENSCAD, "OpenSCAD not installed")
class ExportTests(unittest.TestCase):
    def test_each_shape(self):
        for shape in apriltag_3mf.SHAPES:
            with self.subTest(shape=shape), tempfile.TemporaryDirectory() as tmp:
                path = apriltag_3mf.export(range(1, 4), shape, tmp, tag_size=25)
                with zipfile.ZipFile(path) as z:
                    config = z.read(scad_to_3mf.CONFIG).decode()
                self.assertEqual(config.count("<object "), 3)
                self.assertEqual(config.count('key="extruder" value="2"'), 3)


if __name__ == "__main__":
    unittest.main()
