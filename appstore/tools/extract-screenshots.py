#!/usr/bin/env python3
"""Extract and validate real XCTest captures from an xcresult.

Usage:
    python3 appstore/tools/extract-screenshots.py build/example.xcresult --device iphone
    python3 appstore/tools/extract-screenshots.py build/example.xcresult --device iphone --language de

All selected languages and all 12 scenes must occur exactly once, in the
correct native resolution for the selected device. No files are copied until
the entire bundle passes. Omit --device for the legacy <out>/<lang> layout
(no device-specific size validation); --language still selects expected shots.
"""
import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from screenshot_matrix import DEVICES, LANGUAGE_TESTS, SCENES, png_size

# The attachment's suggested filename can include an extension, numbered
# collision suffix or XCTest's _<index>_<UUID> suffix.
NAME_RE = re.compile(r"^(?P<lang>" + "|".join(map(re.escape, LANGUAGE_TESTS)) +
                     r")-(?P<scene>" + "|".join(map(re.escape, SCENES)) +
                     r")(?:\s*\(\d+\)|_\d+(?:_[0-9a-fA-F-]{36})?)?$")

def parse_name(name):
    match = NAME_RE.fullmatch(Path(name).stem)
    return (match["lang"], match["scene"]) if match else None

def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def export_modern(bundle: Path, dest: Path):
    """Xcode 16+: returns {exported_filename: attachment_name} or None."""
    result = run([
        "xcrun", "xcresulttool", "export", "attachments",
        "--path", str(bundle), "--output-path", str(dest),
    ])
    if result.returncode != 0:
        return None
    manifest_path = dest / "manifest.json"
    if not manifest_path.exists():
        return None
    mapping = {}
    for entry in json.loads(manifest_path.read_text()):
        for attachment in entry.get("attachments", []):
            exported = attachment.get("exportedFileName")
            suggested = attachment.get("suggestedHumanReadableName") or ""
            if exported:
                mapping[exported] = suggested
    return mapping


def export_legacy(bundle: Path, dest: Path):
    """Xcode <=15: walk the legacy JSON tree for attachment payloads."""
    result = run([
        "xcrun", "xcresulttool", "get", "--legacy",
        "--path", str(bundle), "--format", "json",
    ])
    if result.returncode != 0:
        print(result.stderr, file=sys.stderr)
        return None
    tree = json.loads(result.stdout)
    mapping = {}

    def walk(node):
        if isinstance(node, dict):
            name = node.get("name", {}).get("_value", "") if isinstance(node.get("name"), dict) else ""
            payload = node.get("payloadRef", {})
            payload_id = payload.get("id", {}).get("_value") if isinstance(payload, dict) else None
            if name and payload_id and parse_name(name):
                filename = f"capture-{len(mapping)}.png"
                out = dest / filename
                exported = run([
                    "xcrun", "xcresulttool", "export", "--legacy",
                    "--path", str(bundle), "--id", payload_id,
                    "--type", "file", "--output-path", str(out),
                ])
                if exported.returncode == 0 and out.exists():
                    mapping[filename] = name
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for item in node:
                walk(item)

    walk(tree)
    return mapping or None



def validate_captures(mapping, staging, device, language):
    languages = LANGUAGE_TESTS if language == "all" else (language,)
    expected = {(lang, scene) for lang in languages for scene in SCENES}
    found = {}
    dimensions = set()
    errors = []
    for exported, name in sorted(mapping.items()):
        capture = parse_name(name)
        if capture is None:
            continue  # system/diagnostic attachments
        if capture not in expected:
            errors.append(f"Unexpected capture: {name}")
            continue
        if capture in found:
            errors.append(f"Duplicate capture: {name}")
            continue
        source = staging / exported
        if not source.is_file():
            errors.append(f"Missing exported file for {name}")
            continue
        try:
            size = png_size(source)
        except (OSError, ValueError) as exc:
            errors.append(str(exc))
            continue
        if device and size not in DEVICES[device]["sizes"]:
            errors.append(f"Wrong PNG size for {name}: {size}; expected {DEVICES[device]['sizes']}")
            continue
        found[capture] = source
        dimensions.add(size)
    if len(dimensions) > 1:
        errors.append(f"Mixed resolutions in one device run: {sorted(dimensions)}")
    missing = expected - found.keys()
    if missing:
        errors.append("Missing captures: " + ", ".join(f"{lang}-{scene}" for lang, scene in sorted(missing)))
    if errors:
        raise ValueError("\n".join(errors))
    return found, dimensions.pop()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("out_dir", nargs="?", type=Path, default=Path("appstore/screenshots/raw"))
    parser.add_argument("--device", choices=DEVICES)
    parser.add_argument("--language", default="all", choices=["all", *LANGUAGE_TESTS])
    args = parser.parse_args()
    if not args.bundle.exists():
        print(f"No such result bundle: {args.bundle}", file=sys.stderr)
        return 1
    with tempfile.TemporaryDirectory() as tmp:
        staging = Path(tmp)
        mapping = export_modern(args.bundle, staging) or export_legacy(args.bundle, staging)
        if not mapping:
            print("Could not export attachments; check the xcresult and XCTest run.", file=sys.stderr)
            return 1
        try:
            found, size = validate_captures(mapping, staging, args.device, args.language)
        except ValueError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 1

        output = args.out_dir / args.device if args.device else args.out_dir
        for lang, scene in sorted(found):
            target = output / lang / f"{scene}.png"
            target.parent.mkdir(parents=True, exist_ok=True)
            # All combinations/dimensions were validated before any file is copied.
            shutil.copyfile(found[lang, scene], target)
            print(target)
    print(f"\nValidated {len(found)} screenshots, all {size} -> {output}")
    return 0

if __name__ == "__main__":
    sys.exit(main())
