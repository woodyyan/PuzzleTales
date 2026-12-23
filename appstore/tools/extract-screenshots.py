#!/usr/bin/env python3
"""Extract App Store screenshots from an .xcresult bundle.

ScreenshotTests stores each capture as an attachment named "<lang>-<scene>"
(e.g. "zh-Hans-hotspot-underglow-03"). This script exports the attachments
and reorganizes them as <out>/<lang>/<scene>.png.

Usage:
    python3 appstore/tools/extract-screenshots.py build/Screenshots.xcresult [out-dir]

Default out-dir: appstore/screenshots/raw

Xcode version notes:
  * Xcode 16+: `xcrun xcresulttool export attachments --path <bundle>
    --output-path <dir>` writes the files plus a manifest.json mapping each
    exported file to its attachment name. This script uses that.
  * Xcode 15 and earlier: `export attachments` does not exist; the legacy
    route is `xcrun xcresulttool get --legacy --path <bundle> --format json`
    to walk the result tree for attachment payloads, then
    `xcresulttool export --type file --id <payload-id>`. If the modern
    export fails, this script falls back to the legacy walk automatically.
"""

import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

# Longest-first so "zh-Hans" wins over any shorter prefix.
LANGUAGES = ["zh-Hans", "zh-Hant", "en", "ja", "ko"]
NAME_RE = re.compile(r"^(?P<lang>" + "|".join(LANGUAGES) + r")-(?P<scene>.+)$")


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
            if name and payload_id and NAME_RE.match(name):
                filename = f"{name}.png"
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


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    bundle = Path(sys.argv[1])
    out_dir = Path(sys.argv[2]) if len(sys.argv) > 2 else Path("appstore/screenshots/raw")
    if not bundle.exists():
        print(f"No such result bundle: {bundle}", file=sys.stderr)
        return 1

    with tempfile.TemporaryDirectory() as tmp:
        staging = Path(tmp)
        mapping = export_modern(bundle, staging) or export_legacy(bundle, staging)
        if not mapping:
            print("Could not export attachments from the bundle. "
                  "Check the Xcode version and that ScreenshotTests ran.", file=sys.stderr)
            return 1

        copied, skipped = 0, []
        for exported_name, attachment_name in sorted(mapping.items()):
            # Suggested names may carry an extension or a " (1)" suffix.
            clean = re.sub(r"\s*\(\d+\)$", "", Path(attachment_name).stem)
            match = NAME_RE.match(clean)
            source = staging / exported_name
            if not match or not source.exists():
                skipped.append(attachment_name or exported_name)
                continue
            target = out_dir / match["lang"] / f"{match['scene']}.png"
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
            copied += 1
            print(f"{target}")

    print(f"\n{copied} screenshots -> {out_dir} (expect 50 = 5 languages x 10 scenes)")
    if skipped:
        print(f"Skipped non-screenshot attachments: {', '.join(skipped)}")
    return 0 if copied else 1


if __name__ == "__main__":
    sys.exit(main())
