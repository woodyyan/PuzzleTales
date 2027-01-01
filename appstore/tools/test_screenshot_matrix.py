"""Offline regression checks for the screenshot runner/extractor."""
import importlib.util
import os
import re
from pathlib import Path
import struct
import tempfile
import unittest
import zlib

from screenshot_matrix import DEVICES, LANGUAGE_TESTS, SCENES, pick_simulator, png_size

spec = importlib.util.spec_from_file_location("extract_screenshots", Path(__file__).with_name("extract-screenshots.py"))
extract = importlib.util.module_from_spec(spec)
spec.loader.exec_module(extract)

def make_png(width, height):
    def chunk(name, payload):
        return (struct.pack(">I", len(payload)) + name + payload +
                struct.pack(">I", zlib.crc32(name + payload) & 0xffffffff))
    return (b"\x89PNG\r\n\x1a\n" +
            chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)) +
            chunk(b"IDAT", zlib.compress(b"\x00" * ((width * 3 + 1) * height))) +
            chunk(b"IEND", b""))

class ScreenshotMatrixTests(unittest.TestCase):
    def test_capture_contract_matches_swift(self):
        root = Path(__file__).resolve().parents[2]
        swift = (root / "PuzzleTalesUITests" / "ScreenshotTests.swift").read_text()
        fixture = (root / "PuzzleTales" / "PuzzleTalesApp.swift").read_text()
        self.assertEqual(tuple(re.findall(r'Scene\(name: "([^"]+)"', swift)), SCENES)
        methods = dict((language, method) for method, language in re.findall(
            r'func (testScreenshots\w+)\(\).*?Language\(code: "([^"]+)"', swift))
        self.assertEqual(methods, LANGUAGE_TESTS)
        for scene in SCENES:
            if scene != "library":
                self.assertIn(f'case "{scene}":', fixture)
        self.assertIn("StoryLibraryView(imageStore: imageStore, progressStore: progressStore)", fixture)

    def test_device_selection(self):
        def dev(name, udid, available=True):
            return {"name": name, "udid": udid, "isAvailable": available}
        listing = {"devices": {
            "com.apple.CoreSimulator.SimRuntime.iOS-25-0": [dev("iPhone 18 Pro", "unsupported")],
            "com.apple.CoreSimulator.SimRuntime.iOS-26-2": [
                dev("iPhone 16 Pro", "phone"), dev("iPhone 16 Pro Max", "large"),
                dev("iPad Pro 13-inch (M4)", "pad"), dev("iPhone 18 Pro", "hidden", False),
                dev("iPhone Duo", "unsupported-duo")],
            "com.apple.CoreSimulator.SimRuntime.iOS-27-1": [
                dev("iPhone 18 Pro", "latest"), dev("iPhone Duo", "duo")],
        }}
        self.assertEqual(pick_simulator(listing, "iphone")["udid"], "latest")
        self.assertEqual(pick_simulator(listing, "iphone", "phone")["udid"], "phone")
        self.assertEqual(pick_simulator(listing, "ipad")["udid"], "pad")
        self.assertEqual(pick_simulator(listing, "duo-inner")["udid"], "duo")
        self.assertEqual(pick_simulator(listing, "duo-outer")["udid"], "duo")
        with self.assertRaises(ValueError):
            pick_simulator(listing, "duo-inner", "unsupported-duo")
        self.assertEqual(tuple(DEVICES), ("iphone", "ipad", "duo-outer", "duo-inner"))
        self.assertEqual(len(DEVICES) * len(LANGUAGE_TESTS) * len(SCENES), 288)

    def test_missing_german_and_duplicate_and_wrong_display_are_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)
            (p / "phone.png").write_bytes(make_png(1206, 2622))
            (p / "wrong.png").write_bytes(make_png(1398, 2034))
            mapping = {}
            # Each mock export has its own filename; images reuse valid PNG bytes.
            for lang in LANGUAGE_TESTS:
                for scene in SCENES:
                    name = f"{lang}-{scene}"
                    path = p / f"{name}.png"
                    os.link(p / "phone.png", path)
                    mapping[path.name] = name
            result, size = extract.validate_captures(mapping, p, "iphone", "all")
            self.assertEqual(len(result), 72)
            self.assertEqual(size, "1206x2622")
            self.assertEqual(png_size(p / "wrong.png"), "1398x2034")

            missing = {key: name for key, name in mapping.items() if not name.startswith("de-")}
            with self.assertRaisesRegex(ValueError, "de-library"):
                extract.validate_captures(missing, p, "iphone", "all")

            duplicate = dict(mapping, **{"phone.png": "de-library (1).png"})
            with self.assertRaisesRegex(ValueError, "Duplicate capture"):
                extract.validate_captures(duplicate, p, "iphone", "all")

            with self.assertRaisesRegex(ValueError, "Wrong PNG size"):
                extract.validate_captures(mapping, p, "duo-inner", "all")

            german = {key: name for key, name in mapping.items() if name.startswith("de-")}
            self.assertEqual(len(extract.validate_captures(german, p, "iphone", "de")[0]), 12)
            self.assertEqual(extract.parse_name("de-library_0_12345678-1234-1234-1234-123456789abc.png"), ("de", "library"))

if __name__ == "__main__":
    unittest.main()
