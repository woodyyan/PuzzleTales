#!/usr/bin/env python3
"""Validate every App Store Connect metadata field against Apple's limits."""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIELDS = json.loads((ROOT / "metadata" / "fields.json").read_text())
LIMITS = {"name": 30, "subtitle": 30, "promotional_text": 170, "description": 4000}
# Apple counts the keyword field in UTF-8 bytes; ASCII keywords == characters.
KEYWORD_BYTES = 100


def extract(md_text: str, heading: str) -> str:
    m = re.search(rf"^## {re.escape(heading)}.*?\n---\n(.*?)\n---", md_text, re.S | re.M)
    return m.group(1).strip() if m else ""


ok = True
for loc, values in FIELDS["locales"].items():
    text = (ROOT / "metadata" / f"{loc}.md").read_text()
    print(f"\n=== {loc} ===")
    for field, limit in LIMITS.items():
        if field == "description":
            value = extract(text, "描述 (4000)") or extract(text, "說明 (4000)")
        else:
            value = values[field]
        chars = len(value)
        flag = "OK " if chars <= limit else "OVER"
        ok &= chars <= limit
        print(f"  {flag} {field:18s} {chars:4d}/{limit} chars")
        if field != "description" and value != extract(text, {"name": "名稱 (30)" if loc == "zh-Hant" else "名称 (30)", "subtitle": "副標題 (30)" if loc == "zh-Hant" else "副标题 (30)", "promotional_text": "推廣文字 (170)" if loc == "zh-Hant" else "推广文本 (170)"}[field]):
            print(f"       !! fields.json 与 {loc}.md 不一致，请同步")
            ok = False
    kw = values["keywords"]
    b = len(kw.encode("utf-8"))
    flag = "OK " if b <= KEYWORD_BYTES else "OVER"
    ok &= b <= KEYWORD_BYTES
    print(f"  {flag} {'keywords':18s} {b:4d}/{KEYWORD_BYTES} bytes  ({len(kw.split(','))} terms)")
    # Keyword hygiene: no duplicate terms, no spaces, no repeats of name/subtitle words.
    terms = kw.split(",")
    dup = [t for t in set(terms) if terms.count(t) > 1]
    issues = []
    if dup:
        issues.append(f"duplicate: {dup}")
    if " " in kw:
        issues.append("contains spaces")
    indexed = set(re.findall(r"[A-Za-z]+", (values["name"] + " " + values["subtitle"]).lower()))
    overlap = [t for t in terms if t.lower() in indexed]
    if overlap:
        issues.append(f"duplicates name/subtitle words: {overlap}")
    print(f"       hygiene: {'; '.join(issues) if issues else 'clean (no spaces, no dupes, no name/subtitle overlap)'}")

notes = (ROOT / "metadata" / "review-notes.md").read_text()
for label, marker in (("EN", "备注 — 英文版（推荐）"), ("ZH", "备注 — 中文备用版")):
    block = extract(notes, marker)
    b = len(block.encode("utf-8"))
    flag = "OK " if b <= 4000 else "OVER"
    ok &= b <= 4000
    print(f"  {flag} review notes {label:3s} {b:4d}/4000 bytes")

print("\nRESULT:", "ALL FIELDS WITHIN LIMITS" if ok else "FIX THE FLAGGED FIELDS")
raise SystemExit(0 if ok else 1)
