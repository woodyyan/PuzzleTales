"""Single source of truth for simulator selection and raw screenshot validation.

These are App Store display families, not every individual iPhone/iPad model.
Other legacy/smaller sizes can use Apple's scaled screenshots.
"""
import re
import struct

LANGUAGE_TESTS = {
    "en": "testScreenshotsEnglish",
    "zh-Hans": "testScreenshotsSimplifiedChinese",
    "zh-Hant": "testScreenshotsTraditionalChinese",
    "ja": "testScreenshotsJapanese",
    "ko": "testScreenshotsKorean",
    "de": "testScreenshotsGerman",
}

SCENES = (
    "library", "hotspot-underglow-03", "puzzle-underglow-05",
    "detail-underglow", "reader-whale", "detail-balloon",
    "puzzle-summertrain-01", "reader-underglow", "detail-mill",
    "puzzle-cat-01", "bigpicture-overview-town", "bigpicture-gallery-seapost",
)

DEVICES = {
    "iphone": {
        "names": (r"iPhone 18 Pro", r"iPhone 17 Pro", r"iPhone 16 Pro",
                  r"iPhone (?:17|16|15(?: Pro)?|14 Pro)"),
        "minimum": (26, 0), "orientation": "portrait",
        "sizes": ("1206x2622", "1179x2556"), "override": "IPHONE_SIM",
    },
    "iphone-large": {
        "names": (r"iPhone 18 Pro Max", r"iPhone 17 Pro Max", r"iPhone 16 Pro Max",
                  r"iPhone (?:15|14) Pro Max", r"iPhone Air", r"iPhone (?:16|15) Plus"),
        "minimum": (26, 0), "orientation": "portrait",
        "sizes": ("1320x2868", "1290x2796", "1260x2736"), "override": "IPHONE_LARGE_SIM",
    },
    "ipad": {
        "names": (r"iPad Pro.*13.*M5.*", r"iPad Pro.*13.*M4.*",
                  r"iPad Pro.*13.*", r"iPad Air.*13.*", r"iPad Pro.*12\.9.*"),
        "minimum": (26, 0), "orientation": "landscape",
        "sizes": ("2752x2064", "2732x2048"), "override": "IPAD_SIM",
    },
    "duo-outer": {
        "names": (r"iPhone Duo.*(?:outer|cover|front).*", r"iPhone Duo"),
        "minimum": (27, 1), "orientation": "current",
        "sizes": ("1398x2034",), "override": "DUO_OUTER_SIM",
    },
    "duo-inner": {
        "names": (r"iPhone Duo.*(?:inner|main|unfold).*", r"iPhone Duo"),
        "minimum": (27, 1), "orientation": "current",
        "sizes": ("2853x2007",), "override": "DUO_INNER_SIM",
    },
}

def png_size(path):
    with path.open("rb") as stream:
        header = stream.read(24)
    if len(header) != 24 or header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
        raise ValueError(f"Not a PNG screenshot: {path}")
    width, height = struct.unpack(">II", header[16:24])
    return f"{width}x{height}"

def pick_simulator(devices_json, target, override=""):
    """Select an installed, available simulator on a supported runtime."""
    spec = DEVICES[target]
    candidates = []
    for runtime, devices in devices_json.get("devices", {}).items():
        match = re.search(r"\.(?:iOS|iPadOS)-(\d+)(?:-(\d+))?(?:-(\d+))?$", runtime)
        if not match:
            continue
        version = tuple(int(n or 0) for n in match.groups())
        if version[:2] < spec["minimum"]:
            continue
        for dev in devices:
            if not dev.get("isAvailable", False):
                continue
            name, udid = dev["name"], dev["udid"]
            if override:
                if override.casefold() not in (name.casefold(), udid.casefold()):
                    continue
                priority = 0
            else:
                priority = next((i for i, pat in enumerate(spec["names"])
                                 if re.fullmatch(pat, name, re.IGNORECASE)), None)
                if priority is None:
                    continue
            # Prefer intended device model, then newest available runtime.
            candidates.append((-priority, version, name, udid))
    if not candidates:
        label = override or target
        raise ValueError(f"No available {label} simulator on iOS "
                         f"{'.'.join(map(str, spec['minimum']))}+; "
                         f"install it or set {spec['override']} to its name/UDID.")
    _, version, name, udid = max(candidates)
    return {"udid": udid, "name": name, "runtime": ".".join(map(str, version))}
